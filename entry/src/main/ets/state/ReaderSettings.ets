import { PersistenceV2 } from '@kit.ArkUI';
import { ReadingDirection } from '../reader/ReaderMode';

/**
 * 阅读设置（独立持久化 key `ReaderSettings2`）。
 *
 * 为什么单独一条 key：阅读器选项是本项目里最活跃的一组（点击区域、纵向最大宽度还会有后续项），
 * 和站点/显示设置混在一条 key 里，等于每加一个阅读选项都要全员重置一次
 * （`PersistenceV2` 的失效单位是 key，见 `state/AGENTS.md` #24）。
 *
 * 落盘只依赖 `@Trace` 成员，且**必须逐属性赋值**（`settings.readerDirection = x`）。
 * **字段结构一旦落盘就不能再改**：要加字段就换新 key（`ReaderSettings2` → `ReaderSettings3`）。
 * 因此下面把「已知会加」的两个选项一次预留好，避免再换一轮 key。
 */
@ObservedV2
export class ReaderSettings {
  /** 阅读方向（LTR / RTL / 纵向）。 */
  @Trace readerDirection: ReadingDirection = ReadingDirection.LTR;
  /** 前向预加载页数（0–10；默认 3）。 */
  @Trace prefetchAhead: number = 3;
  /** 后向预加载页数（0–10；默认 10）。 */
  @Trace prefetchBehind: number = 10;
  /** 点击区域：0=关闭（单击只切工具栏）/ 1=三段（左上一页·中间切栏·右下一页）。 */
  @Trace tapZones: number = 1;
  /** 纵向模式的图片最大宽度（vp；0 = 不限制，跟屏幕等宽）。 */
  @Trace verticalMaxWidth: number = 0;
  /** 横向双页：0=自动（窗口够宽才双页）/ 1=单页 / 2=双页。 */
  @Trace dualPage: number = 0;
}

/**
 * 全局连接（应用级持久化）。key 字符串只在这里出现一次：调用方一律走这个函数，
 * 不要自己写 `globalConnect({ key: '…' })`——换 key 时漏改一处就会同时存在两份设置状态。
 */
export function readerSettings(): ReaderSettings {
  return PersistenceV2.globalConnect({
    type: ReaderSettings,
    key: 'ReaderSettings2',
    defaultCreator: () => new ReaderSettings()
  })!;
}
