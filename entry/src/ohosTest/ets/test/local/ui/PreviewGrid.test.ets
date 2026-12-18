import { describe, it, expect } from '@ohos/hypium';
import { itemIndexOfPage, previewColumns, rowOfPage } from '../../../../../main/ets/common/PreviewGrid';

/** 预览网格列数数学：手机 3 列不变、平板按容器宽度 4–10 列、上下限夹紧。 */
export default function previewGridTest() {
  describe('PreviewGrid', () => {
    it('phone_stays_three_columns', 0, () => {
      // 393vp 屏 - 32 留白 = 361；320vp 小窗 - 32 = 288。
      expect(previewColumns(361, true)).assertEqual(3);
      expect(previewColumns(288, true)).assertEqual(3);
    });

    it('wider_content_gets_more_columns', 0, () => {
      // 897vp 窗口 - 32 = 865 → 4 列；1137 - 32 = 1105 → 5 列；1969 - 32 = 1937 → 9 列。
      expect(previewColumns(865, false)).assertEqual(4);
      expect(previewColumns(1105, false)).assertEqual(5);
      expect(previewColumns(1937, false)).assertEqual(9);
    });

    it('clamps_between_three_and_ten', 0, () => {
      // 极窄：下限 3（手机上三列是既有版式）；极宽：上限 10（再密只剩页码可看）。
      expect(previewColumns(10, true)).assertEqual(3);
      expect(previewColumns(100000, false)).assertEqual(10);
    });

    it('row_of_page_groups_by_columns', 0, () => {
      expect(rowOfPage(0, 3)).assertEqual(0);
      expect(rowOfPage(2, 3)).assertEqual(0);
      expect(rowOfPage(3, 3)).assertEqual(1);
      expect(rowOfPage(999, 3)).assertEqual(333);
      expect(rowOfPage(5, 0)).assertEqual(5);
    });

    it('item_index_skips_header_item', 0, () => {
      // List 第 0 项是头部，所以页 0 落在 item 1。
      expect(itemIndexOfPage(0, 3)).assertEqual(1);
      expect(itemIndexOfPage(4, 3)).assertEqual(2);
      expect(itemIndexOfPage(9, 9)).assertEqual(2);
    });
  });
}
