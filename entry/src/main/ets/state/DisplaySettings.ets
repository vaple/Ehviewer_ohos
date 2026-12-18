import { PersistenceV2 } from '@kit.ArkUI';
import { ConfigurationConstant } from '@kit.AbilityKit';

/**
 * 显示设置（独立持久化 key `DisplaySettings1`：显示模式 / 缩略图尺寸）。
 *
 * 为什么按领域拆 key：`PersistenceV2` 的失效单位是 key（一条 blob），**key 就是重置半径**。
 * 加一个阅读器选项不该让显示模式跟着回默认（`state/AGENTS.md` #24）。
 *
 * 落盘只依赖 `@Trace` 成员，且**必须逐属性赋值**（`settings.displayMode = x`）。
 * **字段结构一旦落盘就不能再改**：要加字段就换新 key（`DisplaySettings1` → `DisplaySettings2`）。
 */
@ObservedV2
export class DisplaySettings {
  /** 显示模式：0=跟随系统 / 1=浅色 / 2=深色（见 `displayModeToColorMode`）。 */
  @Trace displayMode: number = 0;
  /** 缩略图尺寸（源 `Settings.getThumbResolution`：0 原图 / 1 `_250` / 2 `_300`）。 */
  @Trace thumbSize: number = 0;
}

/**
 * 显示模式 → 系统颜色模式（`ApplicationContext.setColorMode` 用）。
 * 0 跟随系统（NOT_SET，冷启动重应用同样值）/ 1 浅色 / 2 深色；非法值回跟随系统。
 */
export function displayModeToColorMode(mode: number): ConfigurationConstant.ColorMode {
  if (mode === 1) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  }
  if (mode === 2) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
  return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
}

/**
 * 全局连接（应用级持久化）。key 字符串只在这里出现一次：调用方一律走这个函数，
 * 不要自己写 `globalConnect({ key: '…' })`——换 key 时漏改一处就会同时存在两份设置状态。
 */
export function displaySettings(): DisplaySettings {
  return PersistenceV2.globalConnect({
    type: DisplaySettings,
    key: 'DisplaySettings1',
    defaultCreator: () => new DisplaySettings()
  })!;
}
