import { describe, it, expect } from '@ohos/hypium';
import { displayModeToColorMode, DisplaySettings } from '../../../../../main/ets/state/DisplaySettings';
import { SiteSettings } from '../../../../../main/ets/state/SiteSettings';
import { ReaderSettings } from '../../../../../main/ets/state/ReaderSettings';
import { EhSite } from '../../../../../main/ets/network/EhUrl';
import { ReadingDirection } from '../../../../../main/ets/reader/ReaderMode';

/**
 * 设置类逻辑（站点 / 显示 / 阅读三组领域默认值与映射）。
 * 持久化落盘不在这里测（见 `state/AGENTS.md` #10：测试进程写入不落盘）。
 */
export default function settingsTest() {
  describe('Settings', () => {
    it('site_defaults_to_e', 0, () => {
      expect(new SiteSettings().site).assertEqual(EhSite.E);
    });

    it('reader_defaults_are_ltr_and_prefetch_3_10', 0, () => {
      const reader: ReaderSettings = new ReaderSettings();
      expect(reader.readerDirection).assertEqual(ReadingDirection.LTR);
      expect(reader.prefetchAhead).assertEqual(3);
      expect(reader.prefetchBehind).assertEqual(10);
      // 点击区域默认开启三段；纵向默认不限宽。
      expect(reader.tapZones).assertEqual(1);
      expect(reader.verticalMaxWidth).assertEqual(0);
    });

    it('per_property_assignment_reads_back', 0, () => {
      const site: SiteSettings = new SiteSettings();
      site.site = EhSite.EX;
      expect(site.site).assertEqual(EhSite.EX);

      const reader: ReaderSettings = new ReaderSettings();
      reader.readerDirection = ReadingDirection.VERTICAL;
      reader.tapZones = 0;
      expect(reader.readerDirection).assertEqual(ReadingDirection.VERTICAL);
      expect(reader.tapZones).assertEqual(0);
    });

    it('display_defaults_follow_system_and_original_thumb', 0, () => {
      const display: DisplaySettings = new DisplaySettings();
      expect(display.displayMode).assertEqual(0);
      expect(display.thumbSize).assertEqual(0);
    });

    it('displayMode_maps_to_color_mode', 0, () => {
      expect(displayModeToColorMode(0)).assertEqual(-1);
      expect(displayModeToColorMode(1)).assertEqual(1);
      expect(displayModeToColorMode(2)).assertEqual(0);
    });
  });
}
