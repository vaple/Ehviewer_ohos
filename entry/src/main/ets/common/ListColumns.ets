/**
 * 列表页卡片列数（内容宽度驱动，等价于官方「重复布局 · 列表布局」的连续版）。
 *
 * 官方表是 sm 1 / md 2 / lg 3，按窗口断点跳档；我们的卡片是「84 图标 + 标题 + 两行 meta」的
 * **横向卡片**（不是封面在上面的网格块），标题要占宽度，所以用「最小卡片宽」连续算：
 * 每张卡至少 380vp，宁可少一列也不把标题挤成省略号。
 * 结果：<760vp 内容宽 1 列；760–1140vp 2 列；≥1140vp 3 列（上限 3：再密就退化成图标网格）。
 *
 * 宽度用官方 `@Env(SystemProperties.WINDOW_SIZE)`（vp，窗口拖动/折叠/分屏自动刷新），
 * 不自己监听 `windowSizeChange`。
 */

/** 单张卡片的最小宽度（vp）。 */
export const CARD_MIN_W: number = 380;
/** 列数上限：卡片是横向行，4 列以上会退化成图标网格（那是另一种卡片形态）。 */
export const LIST_COLUMNS_MAX: number = 3;

/**
 * 一屏放几列。
 * @param contentW 列表内容区宽度（vp，已扣掉页面左右留白）
 */
export function listColumns(contentW: number): number {
  const fit: number = Math.floor(Math.max(0, contentW) / CARD_MIN_W);
  return Math.max(1, Math.min(LIST_COLUMNS_MAX, fit));
}

/**
 * 把一维列表切成每行 `columns` 个的二维数组（最后一行可以不满）。
 * 纯函数：`Repeat` 直接用它，页面不用自己算下标。
 */
export function groupRows<T>(items: T[], columns: number): T[][] {
  const cols: number = columns > 0 ? columns : 1;
  const rows: T[][] = [];
  if (items.length === 0) {
    return rows;
  }
  for (let i = 0; i < items.length; i += cols) {
    const row: T[] = [];
    for (let c = 0; c < cols && i + c < items.length; c++) {
      row.push(items[i + c]);
    }
    rows.push(row);
  }
  return rows;
}

/**
 * 行号 → 该行最后一个 item 的下标（`onScrollIndex` 报的是行号，预取判断要 item 数）。
 * 空列表或越界时回 0，调用方不会再拿它做除法。
 */
export function lastItemIndexOfRow(row: number, columns: number, total: number): number {
  const cols: number = columns > 0 ? columns : 1;
  const last: number = (row + 1) * cols - 1;
  return Math.max(0, Math.min(last, total > 0 ? total - 1 : 0));
}
