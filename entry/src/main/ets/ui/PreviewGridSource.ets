import { PreviewCell } from '../model/PreviewCell';

/**
 * 详情页预览网格的 `LazyForEach` 数据源：**一页一项**，列数由 `Grid.columnsTemplate` 决定。
 *
 * 为什么现在能「一页一项」：网格是 `Grid` + `GridLayoutOptions.irregularIndexes=[0]`
 * （头部占满整行），因此不再受 `List.lanes` 那条限制（`lanes` 会把头部也当成一个格子）。
 *
 * 为什么固定总页数：列数随容器宽度变，但页数从详情回来那一刻就定了——滚动范围稳定
 * （不会「越滚越长」），未取到的页先用「页码灰块」占位，取到一块就只改那几格的 `@Trace` 字段
 * （`LazyForEach` 已建好的 item 不会因 `onDataChange` 重跑 builder，见 `ui/AGENTS.md` #65）。
 */
export class PreviewGridSource implements IDataSource {
  private cells: PreviewCell[] = [];
  private listeners: DataChangeListener[] = [];
  /** 代际：每次 `reset` +1，`LazyForEach` 的 key 带上它，换画廊时不会复用旧格子（旧图/旧 ready 态）。 */
  generation: number = 0;

  /** 换画廊 / 详情回来：按总页数重建占位格，并让 `LazyForEach` 重新取数。 */
  reset(pages: number): void {
    const list: PreviewCell[] = [];
    for (let i = 0; i < pages; i++) {
      const cell: PreviewCell = new PreviewCell();
      cell.page = i;
      list.push(cell);
    }
    this.cells = list;
    this.generation += 1;
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  /** 总页数（0 = 详情还没回来）。 */
  pageCount(): number {
    return this.cells.length;
  }

  totalCount(): number {
    return this.cells.length;
  }

  getData(index: number): PreviewCell {
    return this.cells[index];
  }

  /**
   * 把一块（20 页）预览项写进对应页的格子：页码就是下标，不覆盖（块响应的页码只用来定位）。
   * **换画廊的旧响应不靠这里**——由调用方 `ensureChunk` 的 gid 校验兜底。
   */
  apply(cells: PreviewCell[]): void {
    for (let i = 0; i < cells.length; i++) {
      const page: number = cells[i].page;
      if (page < 0 || page >= this.cells.length) {
        continue;
      }
      const target: PreviewCell = this.cells[page];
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
