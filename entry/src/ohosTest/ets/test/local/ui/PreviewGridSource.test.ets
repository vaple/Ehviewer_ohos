import { describe, it, expect } from '@ohos/hypium';
import { PreviewGridSource } from '../../../../../main/ets/ui/PreviewGridSource';
import { PreviewCell } from '../../../../../main/ets/model/PreviewCell';

class RecordingListener implements DataChangeListener {
  reloads: number = 0;

  onDataReloaded(): void {
    this.reloads += 1;
  }
  onDataAdded(_index: number): void {}
  onDataAdd(_index: number): void {}
  onDataMoved(_from: number, _to: number): void {}
  onDataMove(_from: number, _to: number): void {}
  onDataDeleted(_index: number): void {}
  onDataDelete(_index: number): void {}
  onDataChanged(_index: number): void {}
  onDataChange(_index: number): void {}
  onDatasetChange(_operations: DataOperation[]): void {}
}

function cellOf(page: number, url: string): PreviewCell {
  const cell: PreviewCell = new PreviewCell();
  cell.page = page;
  cell.url = url;
  cell.x = 1;
  cell.y = 2;
  cell.w = 200;
  cell.h = 137;
  return cell;
}

export default function previewGridSourceTest() {
  describe('PreviewGridSource', () => {
    it('reset_builds_one_cell_per_page', 0, () => {
      const source: PreviewGridSource = new PreviewGridSource();
      source.reset(7);
      expect(source.totalCount()).assertEqual(7);
      expect(source.pageCount()).assertEqual(7);
      expect(source.getData(0).page).assertEqual(0);
      expect(source.getData(6).page).assertEqual(6);
      expect(source.getData(0).url).assertEqual('');
    });

    it('reset_without_pages_is_empty', 0, () => {
      const source: PreviewGridSource = new PreviewGridSource();
      source.reset(5);
      source.reset(0);
      expect(source.totalCount()).assertEqual(0);
    });

    it('reset_notifies_reload', 0, () => {
      const source: PreviewGridSource = new PreviewGridSource();
      const listener: RecordingListener = new RecordingListener();
      source.registerDataChangeListener(listener);
      source.reset(20);
      expect(listener.reloads).assertEqual(1);
      expect(source.generation).assertEqual(1);
      source.reset(20);
      expect(source.generation).assertEqual(2);
    });

    it('reset_drops_previous_cells', 0, () => {
      const source: PreviewGridSource = new PreviewGridSource();
      source.reset(20);
      source.apply([cellOf(4, 'https://e/x.jpg')]);
      expect(source.getData(4).url).assertEqual('https://e/x.jpg');
      // 换画廊 = 重建：上一本的图不能留在格子里。
      source.reset(20);
      expect(source.getData(4).url).assertEqual('');
    });

    it('apply_writes_fields_and_keeps_page_identity', 0, () => {
      const source: PreviewGridSource = new PreviewGridSource();
      source.reset(20);
      source.apply([cellOf(4, 'https://e/x.jpg')]);
      const cell: PreviewCell = source.getData(4);
      expect(cell.page).assertEqual(4);
      expect(cell.url).assertEqual('https://e/x.jpg');
      expect(cell.w).assertEqual(200);
      expect(cell.h).assertEqual(137);
    });

    it('columns_do_not_affect_storage', 0, () => {
      // 换列数只是 `columnsTemplate` 变了，数据源里仍是「一页一项」。
      const source: PreviewGridSource = new PreviewGridSource();
      source.reset(20);
      source.apply([cellOf(7, 'https://e/x.jpg')]);
      expect(source.getData(7).url).assertEqual('https://e/x.jpg');
      expect(source.totalCount()).assertEqual(20);
    });

    it('apply_ignores_out_of_range_page', 0, () => {
      const source: PreviewGridSource = new PreviewGridSource();
      source.reset(20);
      source.apply([cellOf(99, 'https://e/x.jpg')]);
      let filled: number = 0;
      for (let i = 0; i < source.totalCount(); i++) {
        if (source.getData(i).url.length > 0) {
          filled += 1;
        }
      }
      expect(filled).assertEqual(0);
    });

    it('unregister_stops_reload_notifications', 0, () => {
      const source: PreviewGridSource = new PreviewGridSource();
      const listener: RecordingListener = new RecordingListener();
      source.registerDataChangeListener(listener);
      source.unregisterDataChangeListener(listener);
      source.reset(20);
      expect(listener.reloads).assertEqual(0);
    });
  });
}
