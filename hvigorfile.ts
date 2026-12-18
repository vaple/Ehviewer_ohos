import { appTasks, OhosPluginId, OhosAppContext } from '@ohos/hvigor-ohos-plugin';
import { getNode, hvigor, HvigorNode } from '@ohos/hvigor';
import { execFileSync } from 'child_process';
import { homedir } from 'os';
import { join } from 'path';

/**
 * 内置标签翻译快照（`entry/src/main/resources/rawfile/tagdb.v1.tsv`）**不入库**：
 * 它是第三方词典数据（数万条标签与释义），入库会让 GitCode 等镜像仓把整份内容当源码扫描。
 * 改为构建期生成：脚本自己读本地快照的 `#source`，再对上游发一次条件请求（`If-None-Match`），
 * 内容没变时服务端回 304、几乎不传字节；变了才下 4.3 MB 重新生成。
 *
 * 代价（已与用户确认）：构建与门禁都需要联网，且需要可用的 python 解释器
 * （解释器由下方 resolvePython 探测，不要求调用者 PATH 里必须有 `python`）。
 * 不要改成"缺失就跳过"——那会让构建悄悄产出没有内置翻译的包，而这正是本钩子要防的事。
 */
const TAGDB_SCRIPT = 'scripts/tagdb/build_tagdb.py';

/**
 * 钩子跑在 hvigor **守护进程**里，而守护进程的环境变量是它启动那一刻的快照：
 * 之后在 shell 里改 PATH 不会被已在跑的 daemon 看到，构建命令前现设 `PYTHON=...` 也一样无效。
 * 从 GUI 启动的 DevEco 派生出来的 daemon 更是拿不到用户 shell 的 PATH
 * （实测：`python` 在 zsh 里可用，但 IDE 触发的构建报 `spawnSync python ENOENT`）。
 *
 * 所以解释器不能只依赖调用者的 PATH——那本来也不是构建脚本该假设的东西：
 * 先认 `PYTHON` 显式指定，再按可移植的写法（python3 优先，Linux/macOS 新系统常常没有 python）
 * 在 PATH 里找，最后按各包管理器的标准安装位置兜底。
 */
const PYTHON_CANDIDATES: string[] = [
  'python3',
  'python',
  join(homedir(), '.harmonybrew', 'bin', 'python3'),
  '/opt/homebrew/bin/python3',
  '/usr/local/bin/python3',
  '/usr/bin/python3'
];

function works(python: string): boolean {
  try {
    execFileSync(python, ['-c', 'pass'], { stdio: 'ignore', timeout: 10_000 });
    return true;
  } catch {
    return false;
  }
}

function resolvePython(): string {
  const override = process.env.PYTHON;
  if (override) {
    // 显式指定就是显式指定：不通就直接报错，不要悄悄换一个解释器。
    if (!works(override)) {
      throw new Error(`PYTHON 指定的解释器不可用：${override}`);
    }
    return override;
  }
  const found = PYTHON_CANDIDATES.find(works);
  if (!found) {
    throw new Error(`找不到 python 解释器，已尝试：${PYTHON_CANDIDATES.join(', ')}`);
  }
  return found;
}

function ensureTagdb(): void {
  const python = resolvePython();
  try {
    execFileSync(python, [TAGDB_SCRIPT, '--ensure'], {
      cwd: __dirname,
      stdio: 'inherit',
      timeout: 300_000
    });
  } catch (err) {
    throw new Error(
      `标签翻译快照生成失败（${python} ${TAGDB_SCRIPT} --ensure）：${(err as Error).message}\n` +
      '构建需要联网，且需要可用的 python 解释器（可用 PYTHON 环境变量指定）。\n' +
      '若刚装过 python / 改过 PATH：钩子跑在 hvigor 守护进程里，沿用的是它启动时的环境，' +
      '先 `hvigorw --stop-daemon-all` 再构建；详见 AGENTS.md §5。'
    );
  }
}

/**
 * versionCode 由 AppScope/app.json5 的 versionName 在**构建期**算出并注入，
 * versionName 是唯一真源；磁盘上 app.json5 的 versionCode 只作可读性参考，
 * 每次构建都会被这里覆盖（所以不用手工维护，也不会写回源文件）。
 *
 *   versionCode = major * 1_000_000 + minor * 10_000 + patch * 100
 *   1.0.0 -> 1000000 / 1.0.1 -> 1000100 / 1.2.3 -> 1020300
 */
const SEMVER = /^(\d+)\.(\d+)\.(\d+)$/;

function versionCodeOf(versionName: string): number {
  const matched = SEMVER.exec(versionName);
  if (!matched) {
    throw new Error(
      `versionName 必须是 x.y.z 形式，当前是 ${JSON.stringify(versionName)}（AppScope/app.json5）。` +
      ' versionCode 由它算出，构建不会猜版本。'
    );
  }
  const major = Number(matched[1]);
  const minor = Number(matched[2]);
  const patch = Number(matched[3]);
  if (minor > 99 || patch > 99) {
    throw new Error(`versionName 的 minor/patch 不能超过 99，当前是 ${versionName}（否则公式会串位）`);
  }
  return major * 1_000_000 + minor * 10_000 + patch * 100;
}

hvigor.nodesEvaluated(() => {
  // 快照要先于打包生成（rawfile 会被打进 HAP）；源码里没有任何文件 import 它。
  ensureTagdb();
  const node: HvigorNode = getNode(__filename);
  const appContext = node.getContext(OhosPluginId.OHOS_APP_PLUGIN) as OhosAppContext;
  const appJson = appContext.getAppJsonOpt();
  const versionName = appJson.app.versionName;
  const versionCode = versionCodeOf(versionName);
  if (appJson.app.versionCode !== versionCode) {
    console.log(`[version] versionName ${versionName} -> versionCode ${appJson.app.versionCode} => ${versionCode}`);
    appJson.app.versionCode = versionCode;
    appContext.setAppJsonOpt(appJson);
  }
});

export default {
  system: appTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: []       /* Custom plugin to extend the functionality of Hvigor. */
}
