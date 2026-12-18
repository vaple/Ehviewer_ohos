import { describe, it, expect } from '@ohos/hypium';
import {
  ReleaseClient,
  ReleaseInfo,
  compareVersion,
  isNewer,
  parseRelease,
  parseTagName
} from '../../../../../main/ets/network/ReleaseClient';
import { HttpClient, HttpResponse } from '../../../../../main/ets/network/HttpClient';
import {
  UpdateState,
  updateState,
  updateSummary
} from '../../../../../main/ets/state/UpdateState';
import { UpdateManager, buildDownloadConfig } from '../../../../../main/ets/service/UpdateManager';
import { request } from '@kit.BasicServicesKit';
import { GITHUB_LATEST_JSON } from '../fixtures/updateRelease';

/** 桩 HTTP：注入 latest 响应体或请求失败（单测不碰网络）。 */
class StubHttp implements HttpClient {
  private body: string = '';
  private unreachable: boolean = false;

  static ok(body: string): StubHttp {
    const stub: StubHttp = new StubHttp();
    stub.body = body;
    return stub;
  }

  static down(): StubHttp {
    const stub: StubHttp = new StubHttp();
    stub.unreachable = true;
    return stub;
  }

  get(_url: string): Promise<HttpResponse> {
    if (this.unreachable) {
      return Promise.reject(new Error('github down'));
    }
    const resp: HttpResponse = { status: 200, contentType: 'application/json', body: this.body };
    return Promise.resolve(resp);
  }

  postForm(_url: string, _form: Record<string, string>): Promise<HttpResponse> {
    return Promise.reject(new Error('unused'));
  }

  postJson(_url: string, _body: object): Promise<HttpResponse> {
    return Promise.reject(new Error('unused'));
  }

  getBytes(_url: string): Promise<ArrayBuffer> {
    return Promise.reject(new Error('unused'));
  }
}

export default function updateTest() {
  describe('Update', () => {
    it('parseTagName_strips_v_prefix', 0, () => {
      expect(parseTagName('v1.0.0')).assertEqual('1.0.0');
      expect(parseTagName('1.2.3')).assertEqual('1.2.3');
      expect(parseTagName('v10.2.3')).assertEqual('10.2.3');
      expect(parseTagName('release-1.0') === undefined).assertTrue();
      expect(parseTagName('1.0.0-beta') === undefined).assertTrue();
      expect(parseTagName('') === undefined).assertTrue();
    });

    it('compareVersion_orders_numerically', 0, () => {
      expect(compareVersion('1.0.0', '1.0.1')).assertEqual(-1);
      expect(compareVersion('1.2', '1.2.0')).assertEqual(0);
      expect(compareVersion('2.0.0', '10.0.0')).assertEqual(-1);
      expect(compareVersion('1.0.0', '1.0.0')).assertEqual(0);
      expect(compareVersion('1.1.0', '1.0.9')).assertEqual(1);
    });

    it('isNewer_only_when_remote_higher', 0, () => {
      expect(isNewer('1.0.1', '1.0.0')).assertTrue();
      expect(isNewer('1.0.0', '1.0.0')).assertFalse();
      expect(isNewer('0.9.0', '1.0.0')).assertFalse();
    });

    it('parseRelease_github_fixture', 0, () => {
      const gh: ReleaseInfo | undefined = parseRelease(GITHUB_LATEST_JSON);
      expect(gh === undefined).assertFalse();
      if (gh !== undefined) {
        expect(gh.tag).assertEqual('v1.0.0');
        expect(gh.version).assertEqual('1.0.0');
        expect(gh.hapName).assertEqual('ehviewer-1.0.0.hap');
        expect(gh.hapUrl.endsWith('/ehviewer-1.0.0.hap')).assertTrue();
        expect(gh.notes.indexOf('## 安装') >= 0).assertTrue();
      }
    });

    it('parseRelease_ignores_sha256_asset_and_archives', 0, () => {
      const body: string = '{"tag_name":"v1.2.0","body":"x","assets":[' +
        '{"name":"a.zip","browser_download_url":"https://example.com/a.zip"},' +
        '{"name":"ehviewer-1.2.0.hap.sha256","browser_download_url":"https://example.com/ehviewer-1.2.0.hap.sha256"},' +
        '{"name":"y.hap","browser_download_url":"https://example.com/y.hap"}]}';
      const rel: ReleaseInfo | undefined = parseRelease(body);
      expect(rel?.hapName).assertEqual('y.hap');
      expect(rel?.hapUrl).assertEqual('https://example.com/y.hap');
    });

    it('parseRelease_rejects_prerelease_and_garbage', 0, () => {
      expect(parseRelease('{"tag_name":"v1.2.0","prerelease":true,"assets":[]}') === undefined).assertTrue();
      expect(parseRelease('not json') === undefined).assertTrue();
      expect(parseRelease('{"tag_name":"v1.2.0","assets":[{"name":"a.zip","browser_download_url":"u"}]}') === undefined)
        .assertTrue();
      expect(parseRelease('{"tag_name":"release-1.0","assets":[]}') === undefined).assertTrue();
    });

    it('releaseClient_returns_release_on_success', 0, async () => {
      const client: ReleaseClient = new ReleaseClient(StubHttp.ok(GITHUB_LATEST_JSON));
      const info: ReleaseInfo | undefined = await client.latest();
      expect(info === undefined).assertFalse();
      if (info !== undefined) {
        expect(info.version).assertEqual('1.0.0');
        expect(info.hapUrl.endsWith('/ehviewer-1.0.0.hap')).assertTrue();
      }
    });

    it('releaseClient_returns_undefined_on_bad_json', 0, async () => {
      const info: ReleaseInfo | undefined = await new ReleaseClient(StubHttp.ok('not json')).latest();
      expect(info === undefined).assertTrue();
    });

    it('releaseClient_returns_undefined_when_request_fails', 0, async () => {
      const info: ReleaseInfo | undefined = await new ReleaseClient(StubHttp.down()).latest();
      expect(info === undefined).assertTrue();
    });

    it('updateManager_check_writes_state_on_success', 0, async () => {
      const ok: boolean = await UpdateManager.check(StubHttp.ok(GITHUB_LATEST_JSON));
      const state: UpdateState = updateState();
      expect(ok).assertTrue();
      expect(state.lastCheckOk).assertTrue();
      expect(state.lastCheckAtMs > 0).assertTrue();
      expect(state.latestVersion).assertEqual('1.0.0');
      expect(state.latestTag).assertEqual('v1.0.0');
      expect(state.hapName).assertEqual('ehviewer-1.0.0.hap');
      expect(state.githubUrl.endsWith('/ehviewer-1.0.0.hap')).assertTrue();
    });

    it('updateManager_check_keeps_versions_when_check_fails', 0, async () => {
      const state: UpdateState = updateState();
      state.latestVersion = '9.9.9';
      expect(await UpdateManager.check(StubHttp.down())).assertFalse();
      expect(state.lastCheckOk).assertFalse();
      // 一次失败不能把已知的最新版本抹掉（否则红点会意外消失）
      expect(updateState().latestVersion).assertEqual('9.9.9');
    });

    it('updateSummary_never_claims_latest_before_first_check', 0, () => {
      expect(updateSummary(new UpdateState(), '1.0.0')).assertEqual('尚未检查');
    });

    it('updateSummary_reports_last_failure', 0, () => {
      const state: UpdateState = new UpdateState();
      state.lastCheckAtMs = 1;
      state.lastCheckOk = false;
      expect(updateSummary(state, '1.0.0')).assertEqual('上次检查失败');
    });

    it('updateSummary_reports_latest_and_update', 0, () => {
      const state: UpdateState = new UpdateState();
      state.lastCheckAtMs = 1;
      state.lastCheckOk = true;
      state.latestVersion = '1.0.0';
      expect(updateSummary(state, '1.0.0')).assertEqual('当前已是最新');
      expect(updateSummary(state, '0.9.0')).assertEqual('有新版本 1.0.0');
    });

    it('download_config_carries_picker_uri_and_overwrite', 0, () => {
      // 注意：`request.agent.Mode` / `Action` 在本地单测运行时是 undefined（kit 桩），
      // 断言它们相等会假绿 → 这里只钉我们自己填的值；`mode === FOREGROUND` 由代码审阅 + 真机验证兜。
      const uri: string = 'file://docs/storage/Users/currentUser/Download/ehviewer-1.0.0.hap';
      const config: request.agent.Config = buildDownloadConfig('https://gh/x.hap', uri);
      expect(config.saveas).assertEqual(uri);
      expect(config.url).assertEqual('https://gh/x.hap');
      expect(config.overwrite).assertTrue();
      expect(config.gauge).assertTrue();
    });
  });
}
