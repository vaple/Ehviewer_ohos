import { describe, it, expect } from '@ohos/hypium';
import { CARD_MIN_W, groupRows, lastItemIndexOfRow, listColumns } from '../../../../../main/ets/common/ListColumns';

/** 列表页响应式列数（最小卡片宽 380vp：<2 张宽 1 列、2 张宽 2 列、3 张宽以上 3 列）。 */
export default function listColumnsTest() {
  describe('ListColumns', () => {
    it('columns_follow_card_min_width', 0, () => {
      // 手机 393 - 32 = 361 → 1 列（与现在一致）；840vp 窗口 → 2 列；1969vp → 3 列（上限）。
      expect(listColumns(361)).assertEqual(1);
      expect(listColumns(808)).assertEqual(2);
      expect(listColumns(1105)).assertEqual(2);
      expect(listColumns(1937)).assertEqual(3);
      expect(listColumns(100000)).assertEqual(3);
      expect(listColumns(0)).assertEqual(1);
    });

    it('card_min_width_is_documented', 0, () => {
      expect(CARD_MIN_W).assertEqual(380);
    });

    it('group_rows_keeps_order_and_partial_last_row', 0, () => {
      const rows: number[][] = groupRows([1, 2, 3, 4, 5, 6, 7], 3);
      expect(rows.length).assertEqual(3);
      expect(rows[0].join(',')).assertEqual('1,2,3');
      expect(rows[1].join(',')).assertEqual('4,5,6');
      expect(rows[2].join(',')).assertEqual('7');
    });

    it('group_rows_handles_empty_and_bad_columns', 0, () => {
      expect(groupRows<number>([], 3).length).assertEqual(0);
      const rows: number[][] = groupRows([1, 2], 0);
      expect(rows.length).assertEqual(2);
      expect(rows[0].length).assertEqual(1);
    });

    it('row_index_maps_to_last_item_of_row', 0, () => {
      expect(lastItemIndexOfRow(0, 3, 10)).assertEqual(2);
      expect(lastItemIndexOfRow(2, 3, 10)).assertEqual(8);
      expect(lastItemIndexOfRow(9, 3, 10)).assertEqual(9);
      expect(lastItemIndexOfRow(0, 3, 0)).assertEqual(0);
    });
  });
}
