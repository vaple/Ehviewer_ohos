import { PersistenceV2 } from '@kit.ArkUI';
import { EhSite } from '../network/EhUrl';

/**
 * 站点设置（独立持久化 key `SiteSettings1`）。
 *
 * 为什么按领域拆 key：`PersistenceV2` 的失效单位是 key（一条 blob），**key 就是重置半径**。
 * 站点/显示/阅读三组设置的演进节奏与影响面互不相干，合在一条 key 里等于任何一处加字段
 * 都拖着另外两组一起重置（见 `state/AGENTS.md` #24）。
 *
 * 落盘只依赖 `@Trace` 成员，且**必须逐属性赋值**（`settings.site = x`）——整体替换对象不会触发持久化。
 * **字段结构一旦落盘就不能再改**：要加字段就换新 key（`SiteSettings1` → `SiteSettings2`）。
 */
@ObservedV2
export class SiteSettings {
  /** 站点：默认 E 站；浏览/阅读请选 EX（已登录账号访问 E 站首页拿到的是会员版页面，没有画廊列表）。 */
  @Trace site: EhSite = EhSite.E;
}

/**
 * 全局连接（应用级持久化）。
 *
 * key 字符串只在这里出现一次：调用方一律走这个函数，不要自己写 `globalConnect({ key: '…' })`
 * ——换 key 时漏改一处就会同时存在两份设置状态。
 */
export function siteSettings(): SiteSettings {
  return PersistenceV2.globalConnect({
    type: SiteSettings,
    key: 'SiteSettings1',
    defaultCreator: () => new SiteSettings()
  })!;
}
