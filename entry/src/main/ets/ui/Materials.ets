import { uiMaterial } from '@kit.ArkUI';
import { hdsMaterial, SystemMaterialParams } from '@kit.UIDesignKit';
import { Logger } from '../common/Logger';

/**
 * 材质与版式令牌（档位集中在此）。
 *
 * 约定：
 * - 材质默认值只由 `module.json5` 的 `ohos.arkui.UIMaterial.state=enable` 决定
 *   （Chip / Select / SegmentButton / Toast 等默认吃系统材质），新增页面不要重复写组件级材质；
 *   **半模态是例外**：应用级开关不会为 `bindSheet` 开材质，必须显式给 `SHEET_MATERIAL`；
 * - HDS 组件走 `hdsMaterial.SystemMaterialParams`（`systemMaterialEffect`）；**普通组件**的
 *   `uiMaterial.ImmersiveMaterial`（`.systemMaterial()`）只在 NavDestination 标题栏和 End 位横向 Tabs
 *   底栏生效，内容区自定义容器（评论输入条/提示气泡）设了不渲染——那块只能用 `backgroundBlurStyle`；
 * - 任何材质都不要叠 `backgroundBlurStyle`：模糊层在材质之上，会把材质整块盖掉；
 * - HDS 没有对应组件的面（吸顶条等）用官方 `backgroundBlurStyle`，不自绘。
 */

/** 设备是否支持 HDS 沉浸材质（`getSystemMaterialTypes` 含 IMMERSIVE）。 */
function supportsImmersive(): boolean {
  return hdsMaterial.getSystemMaterialTypes().indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0;
}

/**
 * 材质等级：支持 IMMERSIVE 时交系统自适应（推荐写法），否则降 SMOOTH 防卡顿发热。
 * 纯函数（设备能力作入参），Local 单测覆盖。
 */
export function materialLevelFor(immersiveSupported: boolean): hdsMaterial.MaterialLevel {
  if (immersiveSupported) {
    return hdsMaterial.MaterialLevel.ADAPTIVE;
  }
  return hdsMaterial.MaterialLevel.SMOOTH;
}

/** HDS 组件材质参数（标题栏 / 悬浮底栏 / 任何吃 `systemMaterialEffect` 的 HDS 组件共用）。 */
export const HDS_MATERIAL: SystemMaterialParams = {
  materialType: hdsMaterial.MaterialType.ADAPTIVE,
  materialLevel: materialLevelFor(supportsImmersive())
};

// 档位只在此求值一次：打日志，避免"能力查询早于 UI 就绪"时静默降级成 SMOOTH 无从排查。
Logger.info('Materials', `hds material level=${HDS_MATERIAL.materialLevel} (IMMERSIVE support=${supportsImmersive()})`);

// 材质面只挂官方模糊，不叠 `sys.color.comp_background_*` 之类的底色令牌：
// 那些令牌不透明，叠上去会把模糊整块盖成实心。

/**
 * 半模态（`bindSheet`）材质。**必须在 `SheetOptions` 里显式设置**：官方《组件适配沉浸光感》
 * 写明 `bindSheet` 仅支持组件级开启，应用级开关（`module.json5`）**不会**为半模态默认开材质，
 * `systemMaterial` 默认 undefined 就是一块不透明承托面（与设备算力无关）。
 * 弹窗类浮层用最厚档：内容与背景之间需要清晰的分离。
 */
export const SHEET_MATERIAL: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.ULTRA_THICK
});

/** 半模态背板：材质或不透明底色，二选一（同时存在时底色会把材质整块盖死）。 */
export interface SheetBackdrop {
  backgroundColor: ResourceColor;
  material: uiMaterial.Material | undefined;
}

/**
 * 半模态背板的纯函数（设备能力与降级底色作入参，Local 单测覆盖）。
 * 不支持沉浸材质时 `systemMaterial` 无效果 → 退回不透明底色，避免正文直接叠在页面上。
 */
export function sheetBackdropFor(immersiveSupported: boolean, fallbackBackground: ResourceColor): SheetBackdrop {
  if (immersiveSupported) {
    return { backgroundColor: Color.Transparent, material: SHEET_MATERIAL };
  }
  return { backgroundColor: fallbackBackground, material: undefined };
}

let sheetBackdropCache: SheetBackdrop | undefined = undefined;

/**
 * 当前设备的半模态背板。**必须在 windowStage 创建之后调用**（页面 build 满足；
 * Ability `onCreate` 里读能力会得到「不支持」，误判成降级）。只求值一次并留一条日志。
 */
export function sheetBackdrop(): SheetBackdrop {
  if (sheetBackdropCache === undefined) {
    const supported: boolean = uiMaterial.isImmersiveMaterialSupported();
    sheetBackdropCache = sheetBackdropFor(supported, $r('app.color.bg_secondary'));
    Logger.info('Materials', `sheet backdrop immersive=${supported}`);
  }
  return sheetBackdropCache;
}

/**
 * 普通组件（Row/Column 等）的 `systemMaterial` 只在 `Navigation/NavDestination` 标题栏和
 * `barPosition=BarPosition.End` 的横向 Tabs 底栏生效（官方《开启沉浸光感》明确列出），
 * 内容区里的自定义容器（评论输入条、提示气泡）设了也**不会渲染**——真机上表现为完全透明。
 * 内容区需要毛玻璃时只能用官方 `backgroundBlurStyle`；不要给这些容器写 `ImmersiveMaterial`。
 */

/** 页面横向留白（vp）。与 HDS `HdsListItemCard` 自带的 16vp 侧缩进对齐（同页不允许两套栅格）。 */
export const PAGE_PADDING: number = 16;

/**
 * 内容最大宽度（vp，官方「缩进布局」）：宽屏上通栏的文字/表单行会拉到 1600+vp，读起来要左右甩头。
 * 推送页（设置/我的/评论/下载/屏蔽）统一限到 840 居中；列表页的工具栏可以更宽，另给 `CONTENT_MAX_W_WIDE`。
 */
export const CONTENT_MAX_W: number = 840;

/**
 * 宽屏半模态的显式宽度（vp）。官方 `SheetOptions.preferType` 在窗口 ≥840vp 时默认是「跟手」，
 * 实测（1969vp 窗口）面板只有 ~360vp 宽、高度不吃 detents（底部 42% 是空白）、离触发按钮 610vp——
 * 所以宽屏一律显式 `SheetType.CENTER` + 定宽。
 */
export const SHEET_WIDE_W: number = 640;
/** 评论半模态的宽度（vp）：长评论需要可读宽度，640 太窄。 */
export const SHEET_COMMENTS_W: number = 900;
/** 列表页（含筛选工具栏）的内容最大宽度：比纯文字页宽一档，2 列卡片仍能排得开。 */
export const CONTENT_MAX_W_WIDE: number = 1000;
/** 卡片圆角（vp）。 */
export const CARD_RADIUS: number = 16;
/** 卡片间距（vp）。 */
export const CARD_GAP: number = 10;
/** 列表缩略图圆角（vp）。 */
export const THUMB_RADIUS: number = 12;
/** 可点区域最小边长（vp）。 */
export const TOUCH_MIN: number = 44;
/** 底部悬浮 tab 胶囊占位（vp）：`barBottomMargin 28` + 胶囊高 ~62 + 6 呼吸；列表末尾要留出这么多。 */
export const TAB_BAR_CLEARANCE: number = 96;
/** 详情页悬浮动作条：背板高度（vp，不含安全区）。 */
export const ACTION_BAR_H: number = 56;
/** 动作条主按钮高度（vp）。 */
export const ACTION_BAR_BTN_H: number = 44;
/** 动作条离屏幕底边的距离（vp）。注意：`HdsActionBar` 自己会避让底部安全区，**不要再叠 safeBottom**。 */
export const ACTION_BAR_MARGIN: number = 12;
/**
 * 跳页半模态高度（vp）。内容全是固定高度（输入 44 + 滑杆 + 提示 16 + 条带 140 + 间距），
 * 用固定挡位贴合内容；`SheetSize.FIT_CONTENT` 在真机上仍按默认 60% 渲染，会留一大片空白。
 */
export const JUMP_SHEET_H: number = 380;
/** 阅读选项半模态高度（vp）。内容只有「方向」段控件 + 两个开关行（约 200vp），
 * 默认挡位（LARGE）会拉成近全屏。同 `JUMP_SHEET_H`：`FIT_CONTENT` 真机不生效，只能给固定挡位。
 */
export const READER_SHEET_H: number = 440;
/** 评论输入胶囊高度（vp）。 */
export const COMMENT_BAR_H: number = 52;
/** 评论输入胶囊离屏幕底边的距离（vp，不含安全区）。 */
export const COMMENT_BAR_MARGIN: number = 12;

/**
 * 评论分数色：正分品牌色、负分危险色，`0` / 无分数沿用次级文字色。
 * `+5` / `-3` 的符号已经把含义说清，颜色只做扫读加速，不引入第三套语义色。
 */
export function commentScoreColor(score: number | undefined): ResourceColor {
  if (score === undefined || score === 0) {
    return $r('app.color.text_secondary');
  }
  return score > 0 ? $r('sys.color.brand') : $r('app.color.danger');
}
