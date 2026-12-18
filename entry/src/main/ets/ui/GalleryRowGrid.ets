import { GalleryRow, GalleryRowItem } from './GalleryRow';
import { CARD_GAP } from './Materials';

/**
 * 列表页的一行卡片（最多 `columns` 个，等宽）。
 *
 * 为什么不是 `List.lanes`：列表页的 `List` 里除了卡片还有顶部避让、骨架行、空态/错误态、底部占位，
 * 而 `lanes` 会把**每个** `ListItem` 都变成一个格子——空态/骨架/工具行会被压成一列宽
 * （详情页预览网格踩过同一个坑，见 `ui/AGENTS.md` #69）。所以列表保持单列、行内自己排 N 个。
 *
 * 最后一行不足 N 个时补等宽空位，卡片宽度不会因为「最后一行只有 1 个」而被拉伸。
 */
@ComponentV2
export struct GalleryRowGrid {
  @Require @Param row: GalleryRowItem[];
  @Require @Param columns: number;
  @Event onPick: (item: GalleryRowItem) => void = (_item: GalleryRowItem) => {};

  build() {
    Row({ space: CARD_GAP }) {
      Repeat(this.row)
        .each((ri: RepeatItem<GalleryRowItem>) => {
          Column() {
            GalleryRow({ item: ri.item })
          }
          .layoutWeight(1)
          .onClick(() => {
            this.onPick(ri.item);
          })
        })
        .key((item: GalleryRowItem) => `${item.gid}`)
      // 空位补齐（最多 2 个：列数上限 3）。用条件渲染而不是数组，避免每次 build 分配临时数组。
      if (this.row.length < this.columns) {
        Column().layoutWeight(1)
      }
      if (this.row.length + 1 < this.columns) {
        Column().layoutWeight(1)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }
}
