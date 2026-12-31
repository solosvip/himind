// 整扇窗口的外壳（DESIGN.md「骨架」「布局」，docs/adr/0008、0009）：侧栏 | 列表 | 详情，都画在铺满窗口的同一张纸上。
// 这里把几块拼起来：几栏多宽（useColumns、layout.ts）、侧栏收起和浮出（usePeek）、详情的开关和铺满阅读、拖分隔线（Divider）、
// 拖窗口跨过两栏 ⇄ 一栏时详情滑过去（useCoverSlide）、前进后退（「‹」、⌘[ ⌘]、两指横划 SwipeNav）、
// 快捷键和菜单栏「显示」那几项（useWindowCommands，外框点了也走这里）、红绿灯和拖窗口的地方（useTopBand）、
// 窗口在不在前台（不在时玻璃那一组令牌跟着变）、后台没开的提示；看大图（ImageViewer）、菜单、悬停说明、提示条、确认框画在根上的那几层里。
// 设置（第 21 张工单）是专门的一页：画在列表那一栏里（SettingsPage），⌘, 和菜单栏「设置」都到这里；侧栏换成设置自己的，
// 顶上「‹ 返回」回到进设置之前那一页（⌘[、Esc 也是）；侧栏收着时「‹」挪到工具栏，随时有路出去（2026-11-18 用户定）。
// 列表里选中哪一条、↑↓ 换着看、进来自动打开第一条（第 09 张工单第四段）在 useBrowse；
// X 列表右边的时间轴和滚动时浮出的日期（第四段后半）是 time-rail 模块，摆在列表那一栏上，跳到一段也走 useBrowse。
// 已读和标星（第 12 张工单）：列表工具栏右边「全部 / 未读 / 星标」筛选（每一页各记各的，换了等于换一张列表，从头看），标题后面是这张列表几条；
// 标记走 useMarks（行上的按钮、「更多」和右键菜单 itemMenu、详情工具栏上的星星、U 和 S 键，打开 0.7 秒算读过），侧栏的未读数走 useTallies。
// 分类（第 13 张工单）：一份分类（useCategories）给侧栏和详情；放进分类、拖到侧栏的分类上走 useFiling（T、行上和详情工具栏的标签按钮、菜单）；
// 看一个分类是 path ['分类', 编号] 那一页，列表、时间轴、标题都跟着它。
// 作者（第 14 张工单）：一份作者（useAuthors）给侧栏、作者目录、作者页。作者页是 path ['作者', 编号]：列表只要他的、按发布时间排，
// 最上面资料卡（AuthorProfile），工具栏标题是头像和名字（资料卡滚上去以后才淡入）、不写条数；作者目录是 ['作者']（AuthorDirectory）。
// 点行上、详情里的头像和名字，菜单的「打开作者页」，都从内容里点进去（工具栏有「‹」）；侧栏的作者是最上一层。详情那一栏在 DetailPane。
// 废纸篓和撤销（第 15 张工单）：废纸篓是 path ['废纸篓'] 那一页，列表只要废纸篓里的、没有筛选，最上面一行说明和「清空」（TrashNote）；
// 移到废纸篓、放回、彻底删除、⌘Z 撤销走 useTrash（⌘⌫、行上和详情里的按钮、菜单、拖到侧栏的废纸篓上）。
// 多选（第 16 张工单）：⌘ 点、⇧ 点、⌘A、在空白处拖框（usePicking、useMarquee）；选着两条以上时列表工具栏换成批量操作、
// 详情里是叠起来的卡片（Picked.tsx）。对哪几条做是 itemActions 的事。点到详情里，列表选中的灰块淡一档（焦点不在列表）。
// 搜索（第 18 张工单）：⌘F、工具栏的放大镜在这一页里搜，⇧⌘F 搜全部，都是打开底下那个框（assistant 模块，接线在 AskLayer.tsx）；
// 回车以后到搜索结果页（path ['搜索', 条件]）：列表照条件要（useListPage）、搜到的词标黄，最上面是对得上的作者，工具栏标题写着条件，条数数好了才写。
// 收件箱（公众号这条线第 09 张，nav 的 INBOX）是专门的一页：手机发来、要在 Chrome 里打开才存得了的链接，入口在侧栏齿轮右边。
// 知识库、提示词是专门的一页（nav 的 KB、PROMPTS），整栏铺开，没有详情那一栏：画什么在 PaneBody.tsx。
// 收藏那一套（useBrowse、标记、废纸篓……）这时看到的是「没开着哪一条」。
// 报告、助手改过的一批（nav 的 reportPage、editPage）也是专门的一页，右边那一栏照旧开收藏（papers.tsx、usePaperSide.tsx）。
import { useEffect, useMemo, useRef, useState, useSyncExternalStore, type CSSProperties } from 'react';
import { foldOpen, openBar, toggleAsk } from '../../assistant';
import { useAuthors, useProfile } from '../../authors';
import type { Item, WindowShell } from '../../bridge';
import { useCategories, withChildren } from '../../categories';
import { CommandPalette, openCommandPalette } from '../../command-palette';
import { DropVeil } from '../../drop';
import { createItemsFeed, findItem, orderTime, ranked } from '../../item-list';
import { useInbox } from '../../inbox';
import { openSaveToLibrary, ProgressSheet, SaveSheet, useAnnounceDone } from '../../save-to-library';
import { stepEntry, useIdeaState, useSourceMarks } from '../../library';
import { knownName, useKbCount } from '../../knowledge';
import { forgetPlace } from '../../long-list';
import {
  authorPage,
  canGo,
  categoryPage,
  inAssistant,
  inDirectory,
  inInbox,
  inKb,
  inPrompts,
  kbPage,
  inSettings,
  inArchive, inTrash,
  navBack,
  navForward,
  navGo,
  navLeaveSettings,
  navOpen,
  pageKey,
  useNav,
  type Page,
} from '../../nav';
import { usePaperLook } from '../../paper';
import { focusPromptFind, promptBack, promptKey } from '../../prompt-page';
import { queryHere, searchWords } from '../../search';
import { useKeyText } from '../../shortcuts';
import { layerOpen, PartsLayer, undoTyping } from '../../parts';
import { noteSettingsTab, openAdvanced, openShortcuts, settingsHome, settingsTab, tabByName, useAdvanced } from '../../settings';
import { Sidebar } from '../../sidebar';
import { PhotoStage, type PhotoStageHandle } from '../../photo-detail';
import { clearHome, createHomeFeed, findInHome, focusHomeFinder } from '../../project-home';
import { SOURCES } from '../../sources';
import { TimeRail, type TimeRailHandle } from '../../time-rail';
import { stepBack } from '../../topic-page';
import { ImageViewer } from '../../viewer';
import { AskLayer } from './AskLayer';
import { commandPaletteProps } from './commandWiring';
import { focusOf } from './listKeys';
import { findNotes } from './FindNote';
import { useTrash } from './useTrash';
import { DetailPane } from './DetailPane';
import { Divider } from './Divider';
import { itemActions } from './itemActions';
import { ListBody } from './ListBody';
import { ListLeft } from './ListLeft';
import { SideFoot } from './SideFoot';
import { listTitle } from './listTitle';
import { PickedStack } from './Picked';
import { Pane } from './Pane';
import { PaneBody } from './PaneBody';
import { pageTitle } from './pageTitle';
import { paneOf } from './paneOf';
import { hasSide, paperAt, PaperPage, usePapers } from './papers';
import { photoAt } from './photoAt';
import { SwipeNav } from './SwipeNav';
import { useColumns } from './useColumns';
import { useCoverSlide } from './useCoverSlide';
import { useSteadyList } from './useSteadyList';
import { useDetailMotion } from './useDetailMotion';
import { usePeek } from './usePeek';
import { useFiling } from './useFiling';
import { useMarks } from './useMarks';
import { useTallies } from './useTallies';
import { listSource, sourceCounts } from './sourceCounts';
import { useTopBand } from './useTopBand';
import { useAgentOnline, useWindowActive } from './useWindow';
import { useBrowse } from './useBrowse';
import { useMarquee } from './useMarquee';
import { usePicking } from './usePicking';
import { useWindowCommands, type WindowRun } from './useWindowCommands';
import { useListPage } from './useListPage';
import { usePaperSide } from './usePaperSide';
import { useSearchData } from './useSearchData';
import type { FilterChoice } from './listFilters';
import { paneTools } from './paneTools';
import { useUnreadCount } from './useUnreadCount';
import './shell.css';
import './photoPane.css';

/** 列表记住看到哪用的名字：每一页的每种筛选各记各的 */
const placeOf = (page: string, filter: string | undefined) => `${page}|${filter ?? 'all'}`;

export function App({ shell }: { shell: WindowShell }) {
  const nav = useNav();
  const here = pageKey(nav.page);
  const trash = inTrash(nav.page) || inArchive(nav.page), directory = inDirectory(nav.page);
  // 设置的「高级」露不露（待定第 37 张）：变了重画，地址里写着「高级」时照它
  const advanced = useAdvanced(shell);
  const settings = inSettings(nav.page) ? tabByName(nav.page.path[0]) : null;
  const kbHere = inKb(nav.page), promptsHere = inPrompts(nav.page);
  useAnnounceDone(shell, (id) => navGo(kbPage(['topic', id])));
  const inbox = useInbox(shell), inboxHere = inInbox(nav.page);
  const assistantHere = inAssistant(nav.page), paper = paperAt(shell, nav.page), papers = usePapers(shell, nav.page, paper), lane = papers.lane(paper);
  const listed = !settings && !directory && !kbHere && !promptsHere && !inboxHere && !assistantHere;
  // 收藏那一套看的「开着哪一条」：在知识库、提示词那一页是没有
  const itemNav = kbHere || promptsHere ? { ...nav, detail: null } : nav;
  const list = useListPage(nav.page, listed);
  const { filter, category, author, trash: binned, search, scope, chooseFilter: keepFilter } = list;
  // 列表是哪个来源的（别的来源第 31 张起先藏着，sourceCounts.ts）
  const source = listSource(nav.page, nav.backTo, shell.preview);
  const sourceId = source.id;
  // 有时间轴的：推文、图片墙、GitHub 的墙
  const local = source.look === 'gallery' && !!source.local;
  const railed = source.look === 'tweet' || source.look === 'project' || local;
  // GitHub 的「全部」、分类、尚未归类是它自己的首页（project-home）：时间轴、查找都在页里，右边和工具栏不再各来一份
  const home = source.look === 'project' && !binned && author === null && !search;
  // 图片墙：点开一张不分栏，图从那一格长大占满（photo-detail）
  const photoWall = listed && local;
  const photo = useRef<PhotoStageHandle>(null);
  const searchMarks = useMemo(() => (search?.q ? searchWords(search.q) : undefined), [search]), own = paper?.feed;
  const feed = useMemo(() => own ?? (home ? createHomeFeed(shell, scope) : createItemsFeed(shell, sourceId, scope)), [shell, sourceId, scope, home, own]);
  useEffect(() => {
    feed.start();
    return () => feed.stop();
  }, [feed]);
  const fresh = useSyncExternalStore(feed.subscribe, feed.snapshot);
  // 换筛选时新的那份到之前接着摆上一份（不空一下、详情不关一下，useSteadyList.ts）；换完开哪条照新的那份算（useBrowse）
  const shown = useSteadyList({ feed, state: fresh, place: placeOf(here, filter), page: here });
  const items = shown.state;
  const online = useAgentOnline(shell);
  const active = useWindowActive(shell);
  const tallies = useTallies(shell);
  const unreadHere = useUnreadCount(shell, sourceId, scope);
  const categories = useCategories(shell, sourceId), shelves = categories.all ?? [];
  const authors = useAuthors(shell, sourceId);
  const viewedAuthor = author === null ? undefined : authors.byId.get(author);
  const profile = useProfile(shell, sourceId, viewedAuthor);
  const [sidebarWanted, setSidebarWanted] = useState(true);
  // 铺满窗口阅读（⇧⌘↩）：关上详情、换一页就退出来
  const [full, setFull] = useState(false);
  const win = useRef<HTMLDivElement>(null);
  const sidebar = useRef<HTMLElement>(null);
  const listScroller = useRef<HTMLDivElement>(null);
  const rail = useRef<TimeRailHandle>(null);
  useTopBand(shell);

  // 侧栏只列收过东西的来源：看各来源一共几条，不看装着的这一段
  const { collected, totals, trashed, archived, unsorted, categories: categoryCounts } = useMemo(
    () => sourceCounts(tallies, { source: sourceId, listed: paper ? 0 : items.total, preview: shell.preview }),
    [tallies, sourceId, paper?.feed, items.total, shell],
  );
  const names = {
    ...papers,
    category: (id: number) => (categories.list ? categories.byId.get(id)?.name : ''),
    author: (id: string) => (authors.list ? authors.byId.get(id)?.name : ''),
    kb: (id: string) => knownName(shell, id),
  };
  const titleOf = (page: Page) => pageTitle(page, names);
  const openAuthor = (item: Item) => navGo(authorPage(item.source, item.authorId));
  const detailItem = findItem(items, itemNav.detail);
  // 详情开着的那条交给数据留着：列表接着装、它滑出装着的这一段，详情也不关；换了筛选、新的那份还没装到它时先用正摆着的这条
  useEffect(() => feed.hold(itemNav.detail, detailItem), [feed, itemNav.detail]);
  const opened = detailItem;
  const original = listed && (source.original === true || source.wide === true), read = hasSide(paper, lane);
  const kind = { photo: photoWall, original, project: listed && source.look === 'project', settings: !!settings, beside: read };
  const columns = useColumns({ sidebar: sidebarWanted, opened: opened !== null, full, kind, wall: photoWall || promptsHere });
  const { width, resizing, dragging, filled, layout, layoutWith, laneWidth, beside } = columns;
  const peek = usePeek(() => sidebar.current, layout.sidebar === 'closed');
  // 报告、归过类的一批没点开哪条时右边有自己的一栏，不算开着详情
  const motion = useDetailMotion(opened ? layout.mode : 'none', opened, here, photoWall);
  // 从知识库条目点原话过来的：详情里标黄的是那一句
  const quoted = useSourceMarks(motion.shown?.id);
  useCoverSlide(win, motion.pane, layout.mode, layout.list);

  // 在浮出来的侧栏里选了一项：收回；换了一页、详情没了：退出铺满
  useEffect(() => {
    peek.hide();
    setFull(false);
  }, [here]);
  useEffect(() => {
    if (!opened) setFull(false);
  }, [opened]);

  const toggleSidebar = () => {
    if (peek.state === 'in') return peek.hide();
    const want = layout.sidebar !== 'open';
    setSidebarWanted(want);
    // 放不下（窗口窄、铺满着）：浮在上面，用完收回
    if (want && layoutWith(true).sidebar === 'closed') peek.show();
  };
  const closeDetail = () => {
    // 墙先滚到这一张露着，图好缩回那一格
    if (photoWall && opened) browse.list.current?.reveal(opened.id);
    motion.close(() => navOpen(null));
  };
  // 一次只显示一栏时详情本来就铺满，没有「铺满阅读」；大图在侧栏收着时也是
  const canFull = opened !== null && layout.mode !== 'overlay' && (filled || !photoWall || layout.sidebar === 'open');
  const toggleFull = () => {
    if (canFull) setFull(!full);
  };
  // Esc 一层层退：浮着的侧栏、铺满（和系统里退出全屏一样）、详情、设置（回到进来之前那一页）、
  // 知识库里走进去的那一页（整棵树是头一页，不退；框里打着字先离开框，开着小窗、菜单、⌘K 先归它们；主题页按存入顺序看着的先回整页）、列表里选中的灰块
  const escape = () => {
    if (foldOpen()) return;
    if (peek.state === 'in') peek.hide();
    else if (picking.cancel()) return;
    else if (filled) setFull(false);
    else if (opened) closeDetail();
    else if (inSettings(nav.page)) navLeaveSettings();
    else if (kbHere && nav.page.path.length) {
      if (focusOf(document.activeElement) === 'typing') (document.activeElement as HTMLElement).blur();
      else if (!layerOpen() && !stepBack()) navBack();
    } else if (promptsHere) void promptBack();
    else if (browse.selectedId === null && listed && home) {
      if (!clearHome(shell)) (document.activeElement as HTMLElement | null)?.blur();
    } else browse.clear();
  };
  const openSettings = () => navGo(settingsHome(), { root: true });
  const openTab = (tab: string) => navGo(settingsTab(tab), { root: true });
  const pickModel = () => openTab('AI 功能');
  // GitHub 进来先看满满一面墙，不自动打开第一个
  const splitFits = source.look !== 'project' && layoutWith(sidebarWanted, true).mode === 'split';
  const edge = (dir: 1 | -1) => photo.current?.bump(dir);
  const side = usePaperSide({ shell, paper, detail: itemNav.detail, beside, categories: shelves, motion, reach: (page, id) => browse.reach(page, id) });
  const browse = useBrowse({ feed, items: fresh, nav: itemNav, here, listed, splitFits, mode: layout.mode, motion, closeDetail, edge });
  const picking = usePicking({ items, here, listed, detail: itemNav.detail, browse });
  const picked = picking.picked;
  useMarquee(listScroller, listed ? here : null, picking.box);
  // 点到详情里：列表选中的灰块淡一档；点回列表、按 ↑↓ 恢复
  const [inDetail, setInDetail] = useState(false);
  // 多选着详情里是叠起来的卡片，不算打开了哪一条（不自己标读过）
  const marks = useMarks(shell, feed, picked.length ? null : itemNav.detail);
  const inView = typeof scope.category === 'number' ? withChildren(scope.category, shelves) : scope.category;
  const view = { ...scope, source: sourceId, listed, trash: binned, category: inView };
  const bin = useTrash({ shell, feed, nav: itemNav, here, view, browse, closeDetail });
  const filing = useFiling({
    shell,
    feed,
    categories,
    counts: categoryCounts,
    onPeek: peek.hold,
    onTrash: (targets, archive) => void (archive ? bin.archive(targets) : bin.trash(targets, false)),
    away: scope.category === 'none' ? bin.take : undefined,
    onKb: openSaveToLibrary,
    dragIds: picking.dragIds,
  });
  const findNote = findNotes(shell, categories, filing, browse.reach);
  const emptyCategory = category === null || !categories.list ? undefined : category === 'none' ? category : (categories.byId.get(category) ?? 'gone');
  const searchData = useSearchData(shell, collected, categories, authors, sourceId);
  const { listKey, showMenu, rowActions, pickedRun, chosen } = itemActions({
    ...{ shell, items, listed, detail: itemNav.detail, browse, picking, marks, filing, bin, openAuthor, closeDetail, openTab },
    semantic: searchData.local,
    photo: photoWall ? { open: opened !== null, scroll: (dir) => photo.current?.scroll(dir) } : null,
    onStep: () => setInDetail(false),
  });
  const chooseFilter = (choice: FilterChoice, page = here) => {
    const next = choice === 'all' ? undefined : choice;
    if (page !== here || !listed) return list.narrow(page, next);
    if (next === filter) return;
    picking.clear();
    forgetPlace(placeOf(here, next)); // 换了筛选从头看
    browse.refilter();
    keepFilter(next);
  };
  // ⌘Z、菜单栏「撤销」：焦点在输入框里是输入框自己的撤销（外框菜单栏的「撤销」点了也走这里）
  const key = useKeyText();
  const undo = () => (focusOf(document.activeElement) === 'typing' ? undoTyping() : void bin.undo());
  // ⌘A、菜单栏「全选」：焦点在输入框里是全选打的字，不然选上列表里装着的全部
  const selectAll = () => {
    if (focusOf(document.activeElement) === 'typing') return void document.execCommand('selectAll');
    if (photoWall && opened) closeDetail();
    picking.selectAll();
  };
  // ⌘F：先放好这一页的条件（废纸篓、作者目录、设置没有，搜全部）；⇧⌘F：什么都不放
  const find = () => (listed && home && focusHomeFinder()) || (promptsHere && focusPromptFind()) || openBar(queryHere(nav.page));
  const findAll = () => openBar();
  const sidebarShown = layout.sidebar === 'open' || peek.state === 'in';
  const run: WindowRun = { toggleSidebar, toggleFull, back: () => navBack(), forward: () => navForward(),
    openSettings, openAdvanced: () => openAdvanced(shell), undo, selectAll, find, findAll, ask: toggleAsk, commandPalette: openCommandPalette,
    help: openShortcuts, escape, reach: browse.reach, wall: photoWall || promptsHere || (listed && home),
    list: kbHere ? stepEntry : promptsHere ? promptKey : paper ? (which) => side.key(which, listKey) : listKey };
  useWindowCommands(shell, run, {
    sidebar: sidebarShown,
    full: filled,
    canFull,
    back: canGo(nav, 'back'),
    forward: canGo(nav, 'forward'),
  });

  // 眼前那条：告诉数据（离边近了接着装）、时间轴（「你在这里」、浮出的日期；作者页看发布时间）
  const onViewing = (id: number) => {
    browse.onViewing(id);
    const { items: rows, start } = feed.snapshot();
    const at = rows.findIndex((one) => one.id === id);
    const timeOf = orderTime(scope);
    const before = at > 0 ? timeOf(rows[at - 1]!) : start === 0 ? null : undefined;
    if (at >= 0) rail.current?.viewing(timeOf(rows[at]!), before);
  };

  const at = { settings: settings !== null, inbox: inboxHere, kb: kbHere, prompts: promptsHere, assistant: assistantHere, lane, directory };
  const listCount = listed && !home && author === null && items.status === 'ready' && items.counted && !picked.length ? items.total : undefined;
  const kbTotal = useKbCount(shell, kbHere, nav.page.path, useIdeaState(nav.page.path[1]));
  const counts = { inbox: inbox.links.length, kb: kbTotal, directory: authors.list?.length, reports: papers.count, list: listCount };
  const pane = paneOf(at, source.look, counts);
  const titleHere = !listed || collected.size > 0 || trash || category !== null || author !== null || search ? titleOf(nav.page) : '';

  // 纸（设置「外观」）：铺在 .win 上那一层，和纸透不透出玻璃
  const look = usePaperLook();
  const style = {
    '--list-w': layout.mode === 'split' || layout.mode === 'full' ? `${layout.list}px` : '100%',
    '--detail-w': `${layout.detail}px`,
    '--paper-layer': look.layer,
  } as CSSProperties;
  noteSettingsTab(nav.page);

  return (
    <div
      ref={win}
      className="win"
      data-sidebar={layout.sidebar}
      data-detail={layout.mode}
      data-photos={photoWall || undefined}
      data-peek={peek.state ?? undefined}
      data-inactive={active ? undefined : ''}
      data-paper-see={look.seeThrough || undefined}
      data-uncovering={motion.uncovering || undefined}
      data-resizing={resizing || dragging || undefined}
      data-placing={motion.placing || undefined}
      data-dragging={dragging || undefined}
      style={style}
    >
      <Sidebar
        ref={sidebar}
        page={nav.page}
        collected={collected}
        totals={totals}
        {...{ trashed, archived }}
        unsorted={unsorted}
        categories={categories}
        categoryCounts={categoryCounts}
        dragging={filing.dragging}
        dragOver={filing.dragOver}
        authors={authors}
        shell={shell}
        inbox={inbox.links.length}
        tasks={<SideFoot shell={shell} advanced={advanced} reach={browse.reach} pickModel={pickModel} openTab={openTab} />}
        onToggle={toggleSidebar}
      />
      <div className="sb-edge" {...peek.edgeProps} />
      <main
        className="stage"
        onPointerDownCapture={(event) => {
          const at = event.target instanceof Element ? event.target : null;
          if (at?.closest('.detail-pane')) setInDetail(true);
          else if (at?.closest('.list-pane')) setInDetail(false);
        }}
      >
        <Pane
          // GitHub 首页换分类时不重新装：输入框里的字、滚到哪都还在
          key={listed && home ? `home|${sourceId}` : here}
          className={pane.className}
          scrollerRef={listScroller}
          aside={
            listed && railed && !home && !ranked(scope) && (
              <TimeRail
                ref={rail}
                shell={shell}
                source={sourceId}
                filter={filter}
                category={category ?? undefined}
                author={author ?? undefined}
                trash={binned}
                search={scope.search}
                // 搜索时一共几条数好了才数时间轴（不和列表抢着数）
                total={items.counted ? items.total : 0}
                scroller={listScroller}
                onJump={browse.jumpTo} eyeOffset={() => browse.list.current?.eyeOffset() ?? null}
              />
            )
          }
          // 资料卡在列表最上面（装着的这一段从第一条开始）时，它滚上去以后才写标题
          titleAfter={paper?.kind === 'report' ? '[data-report-head]'
            : listed && viewedAuthor && items.start === 0 && !picked.length ? '[data-author-head]' : undefined}
          title={listTitle({
            ...{ shell, page: nav.page, settings, kb: kbHere, prompts: promptsHere, plain: titleHere },
            ...(listed ? { picked: picked.length, author: viewedAuthor } : { picked: 0, author: undefined }),
          })}
          count={pane.count}
          right={paneTools({
            listed, picked, pickedRun, directory, filtering: !trash && collected.size > 0, source, unread: unreadHere,
            kb: kbHere && { shell, path: nav.page.path }, prompts: promptsHere && shell, paper: paper && { shell, paper },
            filter, onFilter: chooseFilter, searching: search !== null, home, findKey: key('find'), onFind: find,
            meaning: search !== null && searchData.data.semantic && { shell, page: nav.page, openTab, local: searchData.local },
          })}
          left={<ListLeft nav={nav} settings={settings !== null} titleOf={titleOf} onSidebar={toggleSidebar} />}
        >
          <PaneBody {...{ shell, nav, at, settings, online, inbox, authors, source, openTab, resizing }} reach={browse.reach} width={laneWidth}
            onPeek={peek.hold} items={SOURCES.find((one) => collected.has(one.id))?.id ?? sourceId}
            paper={paper && <PaperPage {...{ shell, openTab, paper, side, beside }} opened={opened?.id ?? null} categories={shelves} actions={rowActions}
              width={laneWidth} place={here} onMenu={(item, at, ring) => showMenu([item], at, ring)} />}>
            <ListBody
              {...{ shell, items, source, categories, browse, picking, showMenu, authors, findNote, profile, onViewing, openTab, list, inbox }}
              feed={shown.feed}
              actions={rowActions}
              quiet={inDetail && detailItem !== null}
              marks={searchMarks}
              category={emptyCategory}
              author={viewedAuthor}
              found={searchData.data.authors}
              semantic={searchData.data.semantic}
              onEmpty={() => void bin.empty()}
              width={laneWidth}
              place={shown.place}
            />
          </PaneBody>
        </Pane>
        {photoWall && (
          <PhotoStage ref={photo} shell={shell} page={here} {...photoAt(items, opened)} sidebar={layout.sidebar === 'open'} width={layout.detail}
            onTurn={(dir) => browse.key(dir > 0 ? 'next' : 'prev')} onClose={closeDetail}
            onMenu={(item, at, extra) => showMenu([item], at, undefined, extra)} />
        )}
        <div className="scrim" onClick={closeDetail} />
        <Divider {...columns.divider} />
        <DetailPane
          shell={shell}
          shown={motion.shown}
          hits={items.hits}
          marks={quoted ?? searchMarks}
          quoted={!!quoted}
          pane={motion.pane}
          inner={motion.inner}
          open={opened !== null}
          filled={filled}
          photo={photoWall ? photoAt(items, motion.shown) : null}
          canFull={canFull}
          categories={categories}
          onClose={closeDetail}
          onToggleFull={toggleFull}
          onStar={(item) => marks.toggleStar([item])}
          filing={filing}
          onCopy={(item) => pickedRun.copy([item])}
          onMenu={(item, at, extra) => showMenu([item], at, undefined, extra)}
          onRestore={(item) => void bin.trash([item], true)}
          onPurge={(item) => void bin.purge([item])}
          onCategory={(id, item) => navGo(categoryPage(item.source, id))}
          onAuthor={openAuthor}
          onPickModel={pickModel}
          onSettings={openTab}
          picked={picked.length ? { count: picked.length, body: <PickedStack items={picked} run={pickedRun} /> } : null}
          findFile={(name) => items.items.find((one) => one.file?.name.replace(/\.[^.]+$/, '') === name)}
          onOpenFile={(one) => (browse.open(one.id), browse.list.current?.reveal(one.id))}
          onKb={(one) => openSaveToLibrary([one])}
          {...{ onFollow: browse.follow, trail: nav.trail, onStep: side.step ?? browse.key, rest: side.rest }}
          seat={side.seat ?? ((home && photoAt(items, motion.shown).title) || null)}
          onTag={(tag) => (findInHome(shell, tag), home && nav.page.path.length === 0 ? closeDetail() : navGo({ source: 'github', path: [] }))}
        />
      </main>
      <DropVeil shell={shell} reach={browse.reach} />
      <SwipeNav can={(dir) => canGo(nav, dir)} go={(dir) => (dir === 'back' ? navBack() : navForward())} />
      {filing.dragLayer}
      <ImageViewer shell={shell} />
      <SaveSheet shell={shell} openSettings={openTab} />
      <ProgressSheet shell={shell} openSettings={openTab} openPage={(path) => navGo(kbPage(path))} />
      <AskLayer {...{ shell, layout, width, openTab }} nav={itemNav} title={titleOf(nav.page)} picked={picked.map((one) => one.id)}
        search={searchData} fallbackSource={sourceId} reach={browse.reach} narrow={chooseFilter} />
      <CommandPalette
        {...commandPaletteProps({ shell, source: sourceId, chosen, sidebarShown, collected, authors: searchData.data.authors, categories, tallies, listKey, toggleSidebar, openSettings, reach: browse.reach })}
      />
      <PartsLayer />
    </div>
  );
}
