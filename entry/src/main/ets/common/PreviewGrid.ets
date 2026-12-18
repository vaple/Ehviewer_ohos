/**
 * 详情页预览网格的列数数学（纯函数，可脱设备单测）。
 *
 * 为什么列数要自己算、而不是交给 `List.lanes`：详情页的 `List` 里**除了预览格还有头部与尾项**，
 * 而 `lanes` 会让**每一个** `ListItem` 都变成一个格子——头部（封面 / 标题 / 标签 / 评论）会被压成
 * 一列宽（真机实测 897vp 窗口下头部只剩 1/4 宽，与预览格并排）。`List` 没有「跨列」能力，
 * `ListItemGroup` 也没有 `lanes`，所以只能：**列表保持单列、行内自己排 N 格**。
 */

/** 预览格最小宽度（vp）：sm 档 96 → 393vp 手机仍是 3 列（115vp/格，与改造前逐像素一致）。 */
export const PREVIEW_CELL_MIN_SM: number = 96;
/**
 * 非 sm 档的最小格宽（vp）。站点预览精灵图单格原生就是 200×137 / 200×292 px，
 * 格子再大只是把 200px 的图放大（糊）；200 让平板/电脑落在 4–10 列、放大约 2 倍以内。
 */
export const PREVIEW_CELL_MIN: number = 200;
/** 列数下限：手机上三列是既有版式，任何宽度都不缩到 2 列。 */
export const PREVIEW_COLUMNS_MIN: number = 3;
/** 列数上限：再密就只剩页码可看，且同时可见格数会撑爆精灵图裁剪缓存。 */
export const PREVIEW_COLUMNS_MAX: number = 10;

/**
 * 一屏放几列。
 * @param contentW 列表**内容区**宽度（vp，已扣掉页面左右留白）
 * @param compact 是否 sm/xs 档（手机竖屏；用更小的最小格宽）
 */
export function previewColumns(contentW: number, compact: boolean): number {
  const minCell: number = compact ? PREVIEW_CELL_MIN_SM : PREVIEW_CELL_MIN;
  const fit: number = Math.floor(Math.max(0, contentW) / minCell);
  return Math.max(PREVIEW_COLUMNS_MIN, Math.min(PREVIEW_COLUMNS_MAX, fit));
}

/** 页号 → 行号（列数非法时按 1 列处理，调用方仍会 clamp 到总行数）。 */
export function rowOfPage(page: number, columns: number): number {
  const cols: number = columns > 0 ? columns : 1;
  return Math.floor(Math.max(0, page) / cols);
}

/** 页号 → 该行在 `List` 里的 item 索引（第 0 项是头部，所以要 +1）。 */
export function itemIndexOfPage(page: number, columns: number): number {
  return rowOfPage(page, columns) + 1;
}
