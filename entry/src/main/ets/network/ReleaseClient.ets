/**
 * 更新检查的纯逻辑：tag 解析 / 版本比较 / release JSON 解析。
 *
 * 设计要点：
 * - 只做字符串与 JSON 处理，**不碰网络、不碰设备 API**（本地单测直接跑）。
 * - 解析的是 GitHub Releases API 的 latest 响应：`tag_name` / `body` / `prerelease` /
 *   `assets[].name` / `assets[].browser_download_url`。
 * - 安装包资产按 `name` 以 `.hap` 结尾挑，**不写死文件名**（`ehviewer-x.y.z.hap` 只是当前习惯）。
 */

import { Logger } from '../common/Logger';
import { HttpClient, HttpResponse } from './HttpClient';

/** latest 响应解析出的 release 信息。 */
export interface ReleaseInfo {
  /** tag 原文，如 `v1.1.0`（展示用）。 */
  tag: string;
  /** 去前缀后的版本号，如 `1.1.0`（比较用）。 */
  version: string;
  /** release 说明原文（不做 Markdown 处理）。 */
  notes: string;
  /** 安装包资产原名（保存面板的默认文件名）。 */
  hapName: string;
  /** 安装包下载地址。 */
  hapUrl: string;
}

/** latest 响应里的资产（只取用得上的字段）。 */
interface ReleaseAssetWire {
  name?: string;
  browser_download_url?: string;
}

/** latest 响应。 */
interface ReleaseWire {
  tag_name?: string;
  body?: string;
  prerelease?: boolean;
  assets?: ReleaseAssetWire[];
}

/**
 * tag → 版本号：只去 `v` / `V` 前缀，其余必须全是「数字 + 点」。
 * `release-1.0`、`1.0.0-beta`、空串一律视为无法解析（不猜）。
 */
export function parseTagName(tag: string): string | undefined {
  let text: string = tag.trim();
  if (text.length > 0 && (text.charAt(0) === 'v' || text.charAt(0) === 'V')) {
    text = text.substring(1);
  }
  if (text.length === 0) {
    return undefined;
  }
  const parts: string[] = text.split('.');
  for (let i: number = 0; i < parts.length; i++) {
    const part: string = parts[i];
    if (part.length === 0) {
      return undefined;
    }
    for (let j: number = 0; j < part.length; j++) {
      const code: number = part.charCodeAt(j);
      if (code < 48 || code > 57) {
        return undefined;
      }
    }
  }
  return text;
}

/**
 * 版本比较：逐段按数值比，缺段按 `0`（`1.2` == `1.2.0`）。
 * 入参必须是 `parseTagName` 校验过的字符串（含非数字段时按 `0` 处理，不做二次报错）。
 */
export function compareVersion(a: string, b: string): number {
  const left: string[] = a.split('.');
  const right: string[] = b.split('.');
  const count: number = Math.max(left.length, right.length);
  for (let i: number = 0; i < count; i++) {
    const x: number = i < left.length ? Number(left[i]) : 0;
    const y: number = i < right.length ? Number(right[i]) : 0;
    if (x > y) {
      return 1;
    }
    if (x < y) {
      return -1;
    }
  }
  return 0;
}

/** 远端是否比本地新（任一版本无法解析 → `false`，不提示）。 */
export function isNewer(latest: string, current: string): boolean {
  const remote: string | undefined = parseTagName(latest);
  const local: string | undefined = parseTagName(current);
  if (remote === undefined || local === undefined) {
    return false;
  }
  return compareVersion(remote, local) > 0;
}

/** 挑安装包资产：`name` 以 `.hap` 结尾且下载地址非空（`.hap.sha256`、源码 zip 都不算）。 */
function pickHapAsset(wire: ReleaseWire): ReleaseAssetWire | undefined {
  const assets: ReleaseAssetWire[] | undefined = wire.assets;
  if (assets === undefined) {
    return undefined;
  }
  for (let i: number = 0; i < assets.length; i++) {
    const asset: ReleaseAssetWire = assets[i];
    const name: string | undefined = asset.name;
    const url: string | undefined = asset.browser_download_url;
    if (name === undefined || url === undefined || url.length === 0) {
      continue;
    }
    if (name.endsWith('.hap')) {
      return asset;
    }
  }
  return undefined;
}

/**
 * latest 响应体 → `ReleaseInfo`。
 * 预发布 / tag 无法解析 / 没有 `.hap` 资产 / JSON 不合法 → `undefined`（调用方按「本次检查失败」处理）。
 */
export function parseRelease(body: string): ReleaseInfo | undefined {
  let wire: ReleaseWire;
  try {
    wire = JSON.parse(body) as ReleaseWire;
  } catch (e) {
    return undefined;
  }
  if (wire.prerelease === true) {
    return undefined;
  }
  const tag: string | undefined = wire.tag_name;
  if (tag === undefined) {
    return undefined;
  }
  const version: string | undefined = parseTagName(tag);
  if (version === undefined) {
    return undefined;
  }
  const asset: ReleaseAssetWire | undefined = pickHapAsset(wire);
  if (asset === undefined) {
    return undefined;
  }
  const notes: string = wire.body === undefined ? '' : wire.body;
  const hapName: string = asset.name === undefined ? '' : asset.name;
  const hapUrl: string = asset.browser_download_url === undefined ? '' : asset.browser_download_url;
  return { tag: tag, version: version, notes: notes, hapName: hapName, hapUrl: hapUrl };
}

/** latest 接口：GitHub 是唯一发布源。 */
const GITHUB_LATEST: string = 'https://api.github.com/repos/vaple/Ehviewer_ohos/releases/latest';
/** 检查更新的超时：启动路径上的请求，宁可失败也不能拖慢首帧。 */
const CHECK_TIMEOUT_MS: number = 5000;

/** 取 latest release；失败只记日志并返回 `undefined`，不抛给调用方。 */
export class ReleaseClient {
  private http: HttpClient;

  constructor(http: HttpClient) {
    this.http = http;
  }

  async latest(): Promise<ReleaseInfo | undefined> {
    try {
      const resp: HttpResponse = await this.http.get(GITHUB_LATEST, {
        headers: { 'Accept': 'application/json' },
        timeoutMs: CHECK_TIMEOUT_MS
      });
      const info: ReleaseInfo | undefined = parseRelease(resp.body);
      if (info === undefined) {
        Logger.error('Update', 'release parse failed');
      }
      return info;
    } catch (e) {
      Logger.error('Update', `release fetch failed: ${e}`);
      return undefined;
    }
  }
}
