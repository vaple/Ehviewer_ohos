import { PreviewCell } from '../model/PreviewCell';

/** 预览网格的一行（最多 `columns` 格；最后一页不足一整行时短一行）。 */
export class PreviewRow {
  cells: PreviewCell[] = [];
}

/**
 * 详情页预览网格的 `LazyForEach` 数据源（一行 = N 页，N 由页面按容器宽度算）。
 *
 * 为什么还是「行」而不是「一页一项 + `List.lanes`」：
 * 详情页的 `List` 里除了预览格还有头部与尾项，而 `lanes` 会把**每个** `ListItem` 都变成一个格子，
 * 头部会被压成一列宽（真机实测 897vp 窗口下头部只剩 1/4 宽、与预览格并排）；`List` 没有跨列、
 * `ListItemGroup` 没有 `lanes`，所以只能列表保持单列、行内自己排 N 格（见 `common/PreviewGrid`）。
 *
 * 为什么固定总行数：列数要随容器宽度变，但行数必须从详情回来那一刻就等于 `ceil(pages / columns)`——
 * 滚动范围稳定（不会「越滚越长」），未取到的页先用「页码灰块」占位，取到一块就只改那几格的 `@Trace` 字段
 * （`LazyForEach` 已建好的 item 不会因 `onDataChange` 重跑 builder，见 `ui/AGENTS.md` #65）。
 */
export class PreviewGridSource implements IDataSource {
  private rows: PreviewRow[] = [];
  private listeners: DataChangeListener[] = [];
  /** 列数（行 → 页换算的唯一真值；由页面在容器宽度/断点变化时通过 `reset` 传入）。 */
  columns: number = 3;
  /** 代际：每次 `reset` +1，`LazyForEach` 的 key 带上它，换画廊/换列数时不会复用旧格子（旧图/旧 ready 态）。 */
  generation: number = 0;

  /** 换画廊 / 换列数 / 详情回来：按总页数与列数重建占位行，并让 `LazyForEach` 重新取数。 */
  reset(pages: number, columns: number): void {
    const cols: number = Math.max(1, columns);
    const rows: PreviewRow[] = [];
    const count: number = pages > 0 ? Math.ceil(pages / cols) : 0;
    for (let r = 0; r < count; r++) {
      const row: PreviewRow = new PreviewRow();
      for (let c = 0; c < cols; c++) {
        const page: number = r * cols + c;
        if (page >= pages) {
          break;
        }
        const cell: PreviewCell = new PreviewCell();
        cell.page = page;
        row.cells.push(cell);
      }
      rows.push(row);
    }
    this.columns = cols;
    this.rows = rows;
    this.generation += 1;
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): PreviewRow {
    return this.rows[index];
  }

  /**
   * 把一块（20 页）预览项写进对应页的格子。
   * 页码由行位置决定，不覆盖（块响应的页码只用来定位）；只挡「页码越界 / 该行没有这一格」，
   * **换画廊的旧响应不靠这里**——由调用方 `ensureChunk` 的 gid 校验兜底。
   */
  apply(cells: PreviewCell[]): void {
    const totalPages: number = this.rows.length * this.columns;
    for (let i = 0; i < cells.length; i++) {
      const page: number = cells[i].page;
      if (page < 0 || page >= totalPages) {
        continue;
      }
      const row: PreviewRow = this.rows[Math.floor(page / this.columns)];
      const target: PreviewCell | undefined = row.cells[page % this.columns];
      if (target === undefined || target.page !== page) {
        continue;
      }
      target.url = cells[i].url;
      target.x = cells[i].x;
      target.y = cells[i].y;
      target.w = cells[i].w;
      target.h = cells[i].h;
    }
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const at: number = this.listeners.indexOf(listener);
    if (at >= 0) {
      this.listeners.splice(at, 1);
    }
  }
}
