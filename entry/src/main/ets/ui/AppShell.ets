import { AppStorageV2, CapsuleSegmentButtonV2, LengthMetrics, PersistenceV2, promptAction, SegmentButtonV2ItemOptions, SegmentButtonV2Items, SymbolGlyphModifier, window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { resourceManager } from '@kit.LocalizationKit';
import { BlurStrategy, HdsNavigation, HdsNavigationTitleMode, HdsTabs, HdsTabsController, HdsNavigationMenuContentOptions, ScrollEffectType } from '@kit.UIDesignKit';
import { DiscoverListPage } from './DiscoverListPage';
import { TopListPage } from './TopListPage';
import { MyPage } from './MyPage';
import { GalleryDetailPage } from './GalleryDetailPage';
import { CommentsPage } from './CommentsPage';
import { FavoritesPage } from './FavoritesPage';
import { HistoryPage } from './HistoryPage';
import { BlockListPage } from './BlockListPage';
import { SearchPage } from './SearchPage';
import { ReaderPage } from './ReaderPage';
import { SettingsPage } from './SettingsPage';
import { DownloadsPage } from './DownloadsPage';
import { HDS_MATERIAL, PAGE_PADDING, SHEET_WIDE_W, sheetBackdrop } from './Materials';
import { RANK_CHIPS_H, TITLE_BAR_H } from './NavStyle';
import { RANK_RANGES, RankState } from '../state/RankState';
import { SessionState } from '../state/SessionState';
import { WindowState } from '../state/WindowState';
import { DisplaySettings, displayModeToColorMode, displaySettings } from '../state/DisplaySettings';
import { TagSettings } from '../state/TagSettings';
import { TagDb } from '../tagdb/TagDb';
import { CookieStore } from '../network/CookieStore';
import { downloadManager } from '../service/DownloadManager';
import { UpdateManager, DownloadStart } from '../service/UpdateManager';
import { UpdateState, hasUpdate, SNOOZE_MS, updateState } from '../state/UpdateState';
import { VERSION_NAME } from 'BuildProfile';
import { Logger } from '../common/Logger';

const TAB_TITLES: string[] = ['热门', '订阅', '排行', '我的'];
/** 排行档位胶囊的最大宽度（vp）：宽屏上居中显示，不拉满整行。 */
const RANK_CHIPS_MAX_W: number = 480;

/**
 * 应用主框架：`HdsNavigation` 路由根 + `HdsTabs` 底部四页签（热门/订阅/排行/我的）。
 * push 页（详情/阅读/搜索/收藏/历史/设置…）覆盖 tabs 全屏。
 * tab 根页经 `@Param pageStack` 拿栈（`TabContent` 内无 `NavDestination` 上下文）。
 */
@ComponentV2
export struct AppShell {
  @Local pageStack: NavPathStack = new NavPathStack();
  @Local currentTab: number = 0;
  /** 系统安全区（状态栏 / 手势条，vp；运行时读，不写死机型值）。 */
  private windowState: WindowState = AppStorageV2.connect(WindowState, () => new WindowState())!;
  /** 窗口尺寸（官方 `@Env`，vp）：宽屏半模态改居中面板 + 宽屏侧边导航。 */
  @Env(SystemProperties.WINDOW_SIZE) windowSize: window.SizeInVP;
  private tabsController: HdsTabsController = new HdsTabsController();
  /** 上一次记录的安全区日志（只在数值变化时打，避免 `onAreaChange` 刷屏）。 */
  private lastSafeAreaLog: string = '';
  /** 四 tab 独立滚动器（标题栏渐进模糊联动用；只绑当前 tab，互不干扰）。 */
  private scrollerHot: Scroller = new Scroller();
  private scrollerSub: Scroller = new Scroller();
  private scrollerRank: Scroller = new Scroller();
  private scrollerMine: Scroller = new Scroller();
  /** 显示设置（显示模式解析深浅用；与 `applyDisplayMode` 同一全局连接）。 */
  private displayConfig: DisplaySettings = displaySettings();
  /** 登录态（内存态；`SettingsPage` 写 Cookie 后置位，`MyPage` 读取展示）。 */
  private session: SessionState = AppStorageV2.connect(SessionState, () => new SessionState())!;
  /** 标签翻译开关（独立 key `TagSettings2`；按领域拆 key，见 `state/AGENTS.md` #24）。 */
  private tagSettings: TagSettings = PersistenceV2.globalConnect({
    type: TagSettings,
    key: 'TagSettings2',
    defaultCreator: () => new TagSettings()
  })!;
  /** 排行档位（标题栏胶囊写、`TopListPage` 监听重载）。 */
  private rankState: RankState = AppStorageV2.connect(RankState, () => new RankState())!;
  /** 更新提示半模态（release 说明原文只在这里展示，关于页不再放）。 */
  @Local updatePromptOpen: boolean = false;
  /** 打开半模态前先定好（`bindSheet` 的 builder 只在打开时构建一次）。 */
  @Local promptVersion: string = '';
  @Local promptNotes: string = '';

  /** 冷启动同步登录态（Cookie 本体已落盘；杀进程重启后内存态归零，在此重算）。 */
  private async refreshLoginState(): Promise<void> {
    try {
      const ctx: common.Context =
        this.getUIContext().getHostContext() as common.Context;
      const store: CookieStore = new CookieStore();
      await store.init(ctx);
      this.session.loggedIn = store.has('ipb_member_id');
    } catch (e) {
      // 读不到就保持原态，不挡启动
    }
  }

  /** 初始化下载队列（续传上次未完成的任务；失败只记日志，不挡启动）。 */
  private async initDownloads(): Promise<void> {
    try {
      const ctx: common.Context =
        this.getUIContext().getHostContext() as common.Context;
      await downloadManager.init(ctx);
    } catch (e) {
      Logger.error('Download', `manager init failed: ${e}`);
    }
  }

  /**
   * 冷启动静默检查更新：失败只记日志；有新版且不在「稍后」窗口内才提示。
   * 不 await（首帧不等网络）；提示是半模态（说明原文可滚动，「稍后」= 24 小时内不再弹）。
   */
  private async checkUpdates(): Promise<void> {
    const ok: boolean = await UpdateManager.check();
    if (!ok) {
      return;
    }
    const state: UpdateState = updateState();
    if (!hasUpdate(state, VERSION_NAME)) {
      return;
    }
    if (Date.now() < state.snoozeUntilMs) {
      return;
    }
    this.promptVersion = state.latestVersion;
    this.promptNotes = state.notes;
    this.updatePromptOpen = true;
  }

  /** 提示半模态的内容：说明原文（可滚动）+ 稍后 / 去下载。 */
  @Builder
  updatePromptSheet() {
    Column() {
      Scroll() {
        Text(this.promptNotes.length > 0 ? this.promptNotes : '—')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)

      Row({ space: 12 }) {
        Button('稍后')
          .layoutWeight(1)
          .onClick(() => {
            const state: UpdateState = updateState();
            state.snoozeUntilMs = Date.now() + SNOOZE_MS;
            this.updatePromptOpen = false;
          })
        Button('下载')
          .layoutWeight(1)
          .onClick(() => {
            this.updatePromptOpen = false;
            this.downloadUpdate();
          })
      }
      .width('100%')
      .margin({ top: 16 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_PADDING, right: PAGE_PADDING, bottom: 16 })
  }

  /** 提示里点「下载」：直接弹保存面板 + 交给系统下载服务，不再经过中间页。 */
  private async downloadUpdate(): Promise<void> {
    const ctx: common.Context = this.getUIContext().getHostContext() as common.Context;
    const result: DownloadStart = await UpdateManager.pickAndStart(ctx);
    if (result === DownloadStart.STARTED) {
      promptAction.showToast({ message: '已开始下载，进度见通知栏；下载完请用自签工具签名后安装' });
    } else if (result === DownloadStart.NO_URL) {
      promptAction.showToast({ message: '没有可下载的地址' });
    } else if (result === DownloadStart.FAILED) {
      promptAction.showToast({ message: '下载没能开始，请重试' });
    }
  }

  /**
   * 读取系统避让区（状态栏 / 挖孔 / 手势条），标题栏与内容避让用；读不到保持 0（不挡启动）。
   *
   * **顶部取 `TYPE_SYSTEM` 与 `TYPE_CUTOUT` 的较大值**：刘海/挖孔机型（如顶部大药丸）的挖孔
   * 会低于状态栏高度，只按状态栏避让会让内容（如下拉刷新圈）钻到挖孔下面被挡住。
   */
  private async applySafeArea(): Promise<void> {
    try {
      const ctx: common.Context =
        this.getUIContext().getHostContext() as common.Context;
      const win: window.Window = await window.getLastWindow(ctx);
      // 同步接口（`@ohos.window.d.ts`：`getWindowAvoidArea(type): AvoidArea`），不能 await。
      const sys: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutout: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const bottom: window.AvoidArea =
        win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const topPx: number = Math.max(sys.topRect.height, cutout.topRect.height);
      if (topPx > 0) {
        this.windowState.safeTop = px2vp(topPx);
      }
      if (bottom.bottomRect.height > 0) {
        this.windowState.safeBottom = px2vp(bottom.bottomRect.height);
      }
      // 左右避让：横屏时挖孔可能在左/右边缘（竖屏恒为 0）。取 system 与 cutout 的较大值。
      const leftPx: number = Math.max(sys.leftRect.width, cutout.leftRect.width);
      const rightPx: number = Math.max(sys.rightRect.width, cutout.rightRect.width);
      this.windowState.safeLeft = leftPx > 0 ? px2vp(leftPx) : 0;
      this.windowState.safeRight = rightPx > 0 ? px2vp(rightPx) : 0;
      // 只在数值变化时记（`onAreaChange` 会在每次尺寸变化时重读，别刷日志）。
      const line: string = `system=${sys.topRect.height} cutout=${cutout.topRect.height}` +
        ` nav=${bottom.bottomRect.height} lr=${leftPx}/${rightPx}` +
        ` -> vp top=${this.windowState.safeTop} bottom=${this.windowState.safeBottom}` +
        ` l=${this.windowState.safeLeft} r=${this.windowState.safeRight}`;
      if (line !== this.lastSafeAreaLog) {
        this.lastSafeAreaLog = line;
        Logger.info('Shell', `safe area px: ${line}`);
      }
    } catch (e) {
      Logger.error('Shell', `safe area query failed: ${e}`);
    }
  }

  @Builder
  tabHot() {
    Column({ space: 2 }) {
      SymbolGlyph($r('sys.symbol.flame'))
        .fontSize(22)
        .fontColor([this.currentTab === 0
          ? $r('sys.color.brand') : $r('app.color.text_secondary')])
      Text('热门')
        .fontSize(11)
        .fontColor(this.currentTab === 0
          ? $r('sys.color.brand') : $r('app.color.text_secondary'))
    }
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  tabSub() {
    Column({ space: 2 }) {
      SymbolGlyph($r('sys.symbol.bell'))
        .fontSize(22)
        .fontColor([this.currentTab === 1
          ? $r('sys.color.brand') : $r('app.color.text_secondary')])
      Text('订阅')
        .fontSize(11)
        .fontColor(this.currentTab === 1
          ? $r('sys.color.brand') : $r('app.color.text_secondary'))
    }
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  tabRank() {
    Column({ space: 2 }) {
      SymbolGlyph($r('sys.symbol.ranking_fill'))
        .fontSize(22)
        .fontColor([this.currentTab === 2
          ? $r('sys.color.brand') : $r('app.color.text_secondary')])
      Text('排行')
        .fontSize(11)
        .fontColor(this.currentTab === 2
          ? $r('sys.color.brand') : $r('app.color.text_secondary'))
    }
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  tabMine() {
    Column({ space: 2 }) {
      SymbolGlyph($r('sys.symbol.person'))
        .fontSize(22)
        .fontColor([this.currentTab === 3
          ? $r('sys.color.brand') : $r('app.color.text_secondary')])
      Text('我的')
        .fontSize(11)
        .fontColor(this.currentTab === 3
          ? $r('sys.color.brand') : $r('app.color.text_secondary'))
    }
    .padding({ top: 4, bottom: 4 })
  }

  /** 冷启动重应用显示模式（`setColorMode` 只运行时有效；落盘值在此重放）。 */
  private applyDisplayMode(): void {
    try {
      const host = this.getUIContext().getHostContext() as common.Context;
      host.getApplicationContext()
        .setColorMode(displayModeToColorMode(this.displayConfig.displayMode));
    } catch (e) {
      Logger.error('Shell', `apply display mode failed: ${e}`);
    }
  }

  /** 当前 tab 的滚动器（标题栏 `bindToScrollable` 只跟当前页走）。 */
  private currentScroller(): Scroller {
    if (this.currentTab === 1) {
      return this.scrollerSub;
    } else if (this.currentTab === 2) {
      return this.scrollerRank;
    } else if (this.currentTab === 3) {
      return this.scrollerMine;
    }
    return this.scrollerHot;
  }

  /**
   * 解析后是否为深色（状态栏图标色用）。
   * 依赖 `displayMode`（应用内切换）+ `configVersion`（系统级切换经 `onConfigurationUpdate` 递增），
   * 任一变化即重算，不在 `build` 里做一次性快照。
   */
  @Computed get statusDark(): boolean {
    // 订阅系统配置版本（值本身不用，只为建立依赖）。
    const version: number = this.session.configVersion;
    if (this.displayConfig.displayMode === 2) {
      return true;
    }
    if (this.displayConfig.displayMode === 1) {
      return false;
    }
    try {
      const ctx: common.Context =
        this.getUIContext().getHostContext() as common.Context;
      const colorMode = ctx.getApplicationContext().resourceManager.getConfigurationSync().colorMode;
      return version >= 0 && colorMode === resourceManager.ColorMode.DARK;
    } catch (e) {
      Logger.error('Shell', `color mode query failed: ${e}`);
      return false;
    }
  }

  /** 标题栏搜索入口（"我的"页豁免；HDS 菜单区放大镜图标）。 */
  private searchMenu(): HdsNavigationMenuContentOptions | undefined {
    if (this.currentTab === 3) {
      return undefined;
    }
    return {
      value: [{
        content: {
          icon: new SymbolGlyphModifier($r('sys.symbol.magnifyingglass'))
            .fontColor([$r('app.color.text_primary')]),
          action: () => {
            this.pageStack.pushPath({ name: '搜索' });
          }
        }
      }]
    };
  }

  /** 排行档位：互斥选项用官方胶囊段选（分段按钮自带选中浮起，比高饱和 chip 更接近系统观感）。 */
  private rankSegmentItems(): SegmentButtonV2Items {
    const options: SegmentButtonV2ItemOptions[] = [];
    for (let i = 0; i < RANK_RANGES.length; i++) {
      options.push({ text: RANK_RANGES[i].label });
    }
    return new SegmentButtonV2Items(options);
  }

  private rankIndex(): number {
    for (let i = 0; i < RANK_RANGES.length; i++) {
      if (RANK_RANGES[i].range === this.rankState.range) {
        return i;
      }
    }
    return 0;
  }

  @Builder
  rankChips() {
    Row() {
      CapsuleSegmentButtonV2({
        items: this.rankSegmentItems(),
        selectedIndex: this.rankIndex(),
        $selectedIndex: (index: number) => {
          if (index >= 0 && index < RANK_RANGES.length) {
            this.rankState.select(RANK_RANGES[index].range);
          }
        }
      })
        .width('100%')
        .height(36)
        .constraintSize({ maxWidth: RANK_CHIPS_MAX_W })
    }
    .width('100%')
    .height(52)
    .padding({ left: PAGE_PADDING, right: PAGE_PADDING })
    // 宽屏上限宽：4 个档位拉满 1900vp 时每段都是一个巨型按钮（手机形态被等比放大）。
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  pageMap(name: string) {
    if (name === '搜索') {
      SearchPage();
    } else if (name === '详情') {
      GalleryDetailPage();
    } else if (name === '评论') {
      CommentsPage();
    } else if (name === '收藏') {
      FavoritesPage();
    } else if (name === '历史') {
      HistoryPage();
    } else if (name === '屏蔽') {
      BlockListPage();
    } else if (name === '阅读') {
      ReaderPage();
    } else if (name === '设置') {
      SettingsPage();
    } else if (name === '下载') {
      DownloadsPage();
    }
  }

  /** 宽屏（lg 及以上）：半模态改居中面板。 */
  private wideSheet(): boolean {
    return this.windowSize.width >= 840;
  }

  /**
   * 宽屏（lg 及以上）：四页签移到左侧竖排导航（官方《底部与侧边导航》）。
   * **同时要求高度 ≥500vp**：手机横屏也能落进 lg（实测 925×408vp），那种「又宽又矮」的窗口里
   * 96vp 竖栏 + 三列卡片会把列表压成两行可见——官方也要求横向断点配纵向断点一起用。
   * 用 500 而不是 600：本机浮窗 897×598vp 是正常平板形态，600 会把它误判成「手机横屏」。
   */
  private wideNav(): boolean {
    return this.windowSize.width >= 840 && this.windowSize.height >= 500;
  }

  /** 返回 tab 根：侧栏/底部页签都是从 tab 根出发的入口，切 tab 前要把 push 栈清空。 */
  private popToRoot(): void {
    if (this.pageStack.size() > 0) {
      this.pageStack.clear();
    }
  }

  /** 侧边导航的一项（`@Builder` 参数是快照，选中态必须在这里读 `currentTab`）。 */
  @Builder
  railItem(index: number, icon: Resource, label: string) {
    Column({ space: 2 }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([this.currentTab === index ? $r('sys.color.brand') : $r('app.color.text_secondary')])
      Text(label)
        .fontSize(11)
        .fontColor(this.currentTab === index ? $r('sys.color.brand') : $r('app.color.text_secondary'))
    }
    .width('100%')
    .height(64)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      // 侧栏常驻：详情/阅读这类 push 页在上面时，只切 tab 索引看不见变化（用户报「切 tab 不生效」）。
      // 点任意 tab 都先回到 tab 根；点当前 tab 同样当作「回根」。
      this.popToRoot();
      this.currentTab = index;
      this.tabsController.changeIndex(index);
    })
  }

  /**
   * 宽屏侧边导航。
   *
   * 为什么放在 `HdsNavigation` **外面**（而不是把 `HdsTabs` 竖过来）：`HdsTabs` 的纵向 bar 会把四个页签
   * 竖向居中（HDS 没暴露顶部对齐开关），而且标题栏是整窗宽的，标题会落在栏底板里被读成「栏标题」。
   * 放在外面之后 rail 从窗口顶开始、标题栏只覆盖内容列，两侧各自成列。
   */
  @Builder
  navRail() {
    Column({ space: 2 }) {
      // 顶部留白与标题栏同高，页签从标题栏下沿开始。
      Column().height(this.windowState.safeTop + TITLE_BAR_H)
      this.railItem(0, $r('sys.symbol.flame'), '热门')
      this.railItem(1, $r('sys.symbol.bell'), '订阅')
      this.railItem(2, $r('sys.symbol.ranking_fill'), '排行')
      this.railItem(3, $r('sys.symbol.person'), '我的')
      Blank()
    }
    .width(96)
    .height('100%')
    .backgroundColor($r('app.color.bg_primary'))
    .border({ width: { right: 1 }, color: { right: $r('app.color.divider') } })
  }

  build() {
    Row() {
      if (this.wideNav()) {
        this.navRail()
      }
      HdsNavigation(this.pageStack) {
        HdsTabs({ controller: this.tabsController }) {
        TabContent() {
          DiscoverListPage({ mode: 'popular', pageStack: this.pageStack, scroller: this.scrollerHot })
        }
        .tabBar(this.tabHot)
        TabContent() {
          DiscoverListPage({ mode: 'watched', pageStack: this.pageStack, scroller: this.scrollerSub })
        }
        .tabBar(this.tabSub)
        TabContent() {
          TopListPage({ pageStack: this.pageStack, scroller: this.scrollerRank })
        }
        .tabBar(this.tabRank)
        TabContent() {
          MyPage({ pageStack: this.pageStack, scroller: this.scrollerMine })
        }
        .tabBar(this.tabMine)
      }
      // 宽屏由侧栏接管导航：隐藏 Tabs 自己的悬浮胶囊（高度 0），手机保持原样。
      .barHeight(this.wideNav() ? 0 : 48)
      .barOverlap(!this.wideNav())
      .barPosition(BarPosition.End)
      .vertical(false)
      .barFloatingStyle({
        barBottomMargin: 28,
        // 沉浸光感：与标题栏同一档位令牌（`ui/Materials.ets` 单点改档）。
        systemMaterialEffect: HDS_MATERIAL
      })
      .onChange((index: number) => {
        // 手机底部页签：tab 栏在 push 页下不可见，正常不会触发；保留清栈是为了「返回后立刻切 tab」这类边界。
        this.popToRoot();
        this.currentTab = index;
      })
    }
    .titleBar({
      // 标题栏主动避让状态栏：文字/菜单落到状态栏下方，背景仍可透明铺满。
      avoidLayoutSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          // 官方「渐变模糊」：模糊强度在空间上渐变（边界柔和），是增强沉浸感的推荐档位；
          // 之前的 GRADUAL_BLUR 是随滚动距离加深、边界仍是硬的。
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(TITLE_BAR_H)
        },
        blurStrategy: BlurStrategy.ADAPTIVE,
        // 顶部透明底 + 标题钉死主题文字色（默认浅色内容在浅色列表上不可见）；
        // 滚动态不再铺不透明底色（会遮住材质），交给 GRADUAL_BLUR + systemMaterialEffect 合成。
        originalStyle: {
          backgroundStyle: { backgroundColor: Color.Transparent },
          contentStyle: { titleStyle: { mainTitleColor: $r('app.color.text_primary') } }
        },
        scrollEffectStyle: {
          backgroundStyle: { backgroundColor: Color.Transparent }
        },
        // 沉浸光感：标题栏走系统材质（官方 ADAPTIVE 策略，按设备算力自适应）。
        systemMaterialEffect: HDS_MATERIAL
      },
      content: {
        title: { mainTitle: TAB_TITLES[this.currentTab] },
        menu: this.searchMenu(),
        // 排行档位胶囊：进标题栏底部功能区（不再被渐变层半遮挡）；其他 tab 不占高度。
        bottomBuilder: this.currentTab === 2
          ? { builder: () => { this.rankChips() }, height: RANK_CHIPS_H }
          : undefined
      }
    })
    // 状态栏图标跟主题走（顶部透明底时系统默认浅色图标在浅色列表上不可见）；
    // 滚动态走 HDS 默认。双参签名见 HDS `hdsBaseComponent.d.ets:2363`。
    .systemBarStyle({
      statusBarContentColor: this.statusDark ? '#E5FFFFFF' : '#E6000000'
    }, undefined)
    // 标题栏常驻 + 官方渐变模糊：内容从下方穿过时边界柔和（不再整条隐藏/硬边）。
    .bindToScrollable([this.currentScroller()])
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    // 官方沉浸式：整块导航（标题栏 + 内容区）扩展到系统栏区域，安全区由 HDS/组件自行避让。
    // 不再用 `.padding({top})` 手动推下去（那会留一条平的窗口底色，见 FAQ faqs-arkui-897）。
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    // 与左侧 rail 分宽：导航占剩余空间。
    .layoutWeight(1)
    .height('100%')
    // 折叠屏展开不断裂：Auto 会在宽屏进分栏（左 NavBar + 右空 content），强制 Stack 单栏铺满。
    .mode(NavigationMode.Stack)
    .navDestination(this.pageMap)
    // 页面内容背景：导航内容区默认是系统背景（深色下纯黑），与 `bg_primary` 的页面/侧栏不一致，
    // 限宽页（设置/下载/评论…）两侧就会露出两条纯黑边。
    .backgroundColor($r('app.color.bg_primary'))
    // 更新提示：半模态而不是弹窗——release 说明原文要能滚动看全。
    .bindSheet($$this.updatePromptOpen, this.updatePromptSheet(), {
        preferType: this.wideSheet() ? SheetType.CENTER : undefined,
        width: this.wideSheet() ? SHEET_WIDE_W : undefined,
      title: { title: `发现新版本 ${this.promptVersion}` },
      height: SheetSize.MEDIUM,
      // 半模态材质必须组件级设置（应用级开关不覆盖 `bindSheet`，见 `Materials.ets`）。
      backgroundColor: sheetBackdrop().backgroundColor,
      systemMaterial: sheetBackdrop().material,
      onDisappear: () => {
        this.updatePromptOpen = false;
      }
    })
    .onAppear(() => {
      this.refreshLoginState();
      this.applyDisplayMode();
      this.applySafeArea();
      this.initDownloads();
      this.checkUpdates();
      // 标签翻译：应用级只在这里装一次（页面里不加载）；开关关闭时 ensureLoaded 直接返回、不读文件。
      TagDb.bindSettings(this.tagSettings);
      TagDb.ensureLoaded(this.getUIContext().getHostContext() as common.Context);
    })
    }
    .width('100%')
    .height('100%')
    // 横屏左右挖孔（竖屏恒 0）：根节点统一内缩，页面不用各写一份。
    .padding({ left: this.windowState.safeLeft, right: this.windowState.safeRight })
    // 折叠屏展开 / 横竖屏切换后重新量安全区（尺寸变化 → 重读，不写死）。
    .onAreaChange(() => {
      this.applySafeArea();
    })
    .backgroundColor($r('app.color.bg_primary'))
  }
}
