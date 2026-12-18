/**
 * 详情页预览网格的列数数学（纯函数，可脱设备单测）。
 *
 * 网格容器现在是 `Grid` + `GridLayoutOptions.irregularIndexes=[0]`（头部占满整行、每页一格），
 * 列数由 `columnsTemplate` 决定，这里只负责「当前内容宽度下放几列」和「页号 → Grid item 索引」。
 * 仍然不用 `List.lanes`：`lanes` 会把**每个** `ListItem` 都当成一个格子，头部会被压成一列宽
 * （真机实测 897vp 窗口下头部只剩 1/4 宽）；`List` 也没有跨列能力。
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

/** 页号 → 该页在 `Grid` 里的 item 索引（第 0 项是头部，所以 +1）。 */
export function itemIndexOfPage(page: number): number {
  return Math.max(0, page) + 1;
}
