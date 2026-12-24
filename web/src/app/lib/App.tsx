// 整扇窗口的外壳（DESIGN.md「骨架」「布局」，docs/adr/0008、0009）：侧栏 | 列表 | 详情，都画在铺满窗口的同一张纸上。
// 这里把几块拼起来：几栏多宽（layout.ts）、侧栏收起和浮出（usePeek）、详情的开关和铺满阅读、拖分隔线（Divider）、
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
// 搜索（第 18 张工单）：⌘F、工具栏的放大镜在这一页里搜，⇧⌘F、侧栏的「搜索全部内容」搜全部，都是打开搜索面板（search 模块）；
// 回车以后到搜索结果页（path ['搜索', 条件]）：列表照条件要（useListPage）、搜到的词标黄，最上面是对得上的作者，工具栏标题写着条件，条数数好了才写。
// 收件箱（公众号这条线第 09 张，nav 的 INBOX）是专门的一页：手机发来、要在 Chrome 里打开才存得了的链接，入口在侧栏齿轮右边。
// 知识库（藏着：Shell.later）是专门的一页（nav 的 KB），整栏铺开，没有详情那一栏：画什么在 KnowledgePages.tsx。
// 收藏那一套（useBrowse、标记、废纸篓……）这时看到的是「没开着哪一条」。
import { useEffect, useMemo, useRef, useState, useSyncExternalStore, type CSSProperties } from 'react';
import { AuthorDirectory, AuthorProfile, useAuthors, useProfile } from '../../authors';
import type { Item, WindowShell } from '../../bridge';
import { shownCategories, useCategories, withChildren } from '../../categories';
import { CommandPalette, openCommandPalette } from '../../command-palette';
import { DropVeil } from '../../drop';
import { createItemsFeed, findItem, ItemList, orderTime, ranked } from '../../item-list';
import { InboxPage, useInbox } from '../../inbox';
import { openSaveToLibrary, ProgressSheet, SaveSheet, useAnnounceDone } from '../../save-to-library';
import { stepEntry, useSourceMarks } from '../../library';
import { knownName, useKbCount } from '../../knowledge';
import { forgetPlace } from '../../long-list';
import {
  authorPage,
  canGo,
  categoryPage,
  inDirectory,
  inInbox,
  inKb,
  kbPage,
  inSettings,
  inTrash,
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
import { BLANK, closeSearch, openSearch, queryHere, SearchAuthors, SearchPanel, searchWords } from '../../search';
import { useKeyText } from '../../shortcuts';
import { Avatar, layerOpen, PartsLayer } from '../../parts';
import { noteSettingsTab, openAdvanced, openShortcuts, settingsHome, settingsTab, settingsTitle, SettingsPage, tabByName, useAdvanced } from '../../settings';
import { Sidebar } from '../../sidebar';
import { SOURCES } from '../../sources';
import { TimeRail, type TimeRailHandle } from '../../time-rail';
import { ImageViewer } from '../../viewer';
import { commandPaletteProps } from './commandWiring';
import { focusOf } from './listKeys';
import { TrashNote } from './TrashNote';
import { findNotes } from './FindNote';
import { useTrash } from './useTrash';
import { DetailPane } from './DetailPane';
import { Divider, useDividerWant } from './Divider';
import { itemActions } from './itemActions';
import { listEmpty } from './ListEmpty';
import { ListLeft } from './ListLeft';
import { retryItems } from './retry';
import { SideFoot } from './SideFoot';
import { crumbed, KnowledgeCrumbs } from './KnowledgeCrumbs';
import { KnowledgePages } from './KnowledgePages';
import { PickedStack } from './Picked';
import { computeLayout } from './layout';
import { Pane } from './Pane';
import { pageTitle } from './pageTitle';
import { paneOf } from './paneOf';
import { SwipeNav } from './SwipeNav';
import { useCoverSlide } from './useCoverSlide';
import { useSteadyList } from './useSteadyList';
import { useDetailMotion } from './useDetailMotion';
import { usePeek } from './usePeek';
import { useFiling } from './useFiling';
import { useMarks } from './useMarks';
import { useTallies } from './useTallies';
import { listSource, sourceCounts } from './sourceCounts';
import { useTopBand } from './useTopBand';
import { layoutSizes, useAgentOnline, useWindowActive, useWindowWidth } from './useWindow';
import { useBrowse } from './useBrowse';
import { useMarquee } from './useMarquee';
import { usePicking } from './usePicking';
import { useWindowCommands } from './useWindowCommands';
import { useListPage } from './useListPage';
import { useSearchData } from './useSearchData';
import { OfflineNote } from './OfflineNote';
import type { FilterChoice } from './listFilters';
import { paneTools } from './paneTools';
import { useUnreadCount } from './useUnreadCount';
import './shell.css';

/** 列表记住看到哪用的名字：每一页的每种筛选各记各的 */
const placeOf = (page: string, filter: string | undefined) => `${page}|${filter ?? 'all'}`;

export function App({ shell }: { shell: WindowShell }) {
  const nav = useNav();
  const here = pageKey(nav.page);
  const trash = inTrash(nav.page);
  const directory = inDirectory(nav.page);
  // 设置的「高级」露不露（待定第 37 张）：变了重画，地址里写着「高级」时照它
  const advanced = useAdvanced(shell);
  const settings = inSettings(nav.page) ? tabByName(nav.page.path[0], shell.later) : null;
  const kbHere = shell.later && inKb(nav.page);
  useAnnounceDone(shell, shell.later, (id) => navGo(kbPage(['topic', id])));
  const inbox = useInbox(shell);
  const inboxHere = inInbox(nav.page);
  const listed = !settings && !directory && !kbHere && !inboxHere;
  // 收藏那一套看的「开着哪一条」：在知识库那一页是没有
  const itemNav = kbHere ? { ...nav, detail: null } : nav;
  const { filter, category, author, trash: binned, search, scope, chooseFilter: keepFilter } = useListPage(nav.page, listed);
  // 列表是哪个来源的（别的来源第 31 张起先藏着，sourceCounts.ts）
  const source = listSource(nav.page, nav.backTo, shell.preview);
  const sourceId = source.id;
  const tweets = source.look === 'tweet';
  const searchMarks = useMemo(() => (search?.q ? searchWords(search.q) : undefined), [search]);
  const feed = useMemo(() => createItemsFeed(shell, sourceId, scope), [shell, sourceId, scope]);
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
  const { width, resizing } = useWindowWidth();
  const tallies = useTallies(shell);
  const unreadHere = useUnreadCount(shell, sourceId, scope);
  const categories = useCategories(shell);
  const authors = useAuthors(shell, sourceId);
  const viewedAuthor = author === null ? undefined : authors.byId.get(author);
  const profile = useProfile(shell, sourceId, viewedAuthor);
  const [sidebarWanted, setSidebarWanted] = useState(true);
  // 铺满窗口阅读（⇧⌘↩）：关上详情、换一页就退出来
  const [full, setFull] = useState(false);
  const { wanted, want } = useDividerWant();
  const [dragging, setDragging] = useState(false);
  const win = useRef<HTMLDivElement>(null);
  const sidebar = useRef<HTMLElement>(null);
  const listScroller = useRef<HTMLDivElement>(null);
  const rail = useRef<TimeRailHandle>(null);
  useTopBand(shell);

  // 侧栏只列收过东西的来源：看各来源一共几条，不看装着的这一段
  const { collected, totals, trashed, unsorted, categories: categoryCounts } = useMemo(
    () => sourceCounts(tallies, { source: sourceId, listed: items.total, preview: shell.preview }),
    [tallies, sourceId, items.total, shell],
  );
  const names = {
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
  const original = listed && (source.original === true || source.wide === true);
  const layoutWith = (sidebar: boolean, detailOpen = opened !== null) =>
    computeLayout({ width, sizes: layoutSizes(), sidebarWanted: sidebar, detailOpen, full: full && detailOpen, ...wanted, original, settings: !!settings });
  const layout = layoutWith(sidebarWanted);
  const peek = usePeek(() => sidebar.current, layout.sidebar === 'closed');
  const motion = useDetailMotion(layout.mode, opened, here);
  // 从知识库条目点原话过来的：详情里标黄的是那一句
  const detailMarks = useSourceMarks(motion.shown?.id) ?? searchMarks;
  useCoverSlide(win, motion.pane, layout.mode, layout.list);

  // 在浮出来的侧栏里选了一项：收回；换了一页、详情没了：退出铺满
  useEffect(() => {
    peek.hide();
    setFull(false);
    closeSearch();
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
  const closeDetail = () => motion.close(() => navOpen(null));
  // 一次只显示一栏时详情本来就铺满，没有「铺满阅读」
  const canFull = opened !== null && layout.mode !== 'overlay';
  const toggleFull = () => {
    if (canFull) setFull(!full);
  };
  // Esc 一层层退：浮着的侧栏、铺满（和系统里退出全屏一样）、详情、设置（回到进来之前那一页）、
  // 知识库里走进去的那一页（整棵树是头一页，不退；框里打着字先离开框，开着小窗、菜单、⌘K 先归它们）、列表里选中的灰块
  const escape = () => {
    if (peek.state === 'in') peek.hide();
    else if (picking.cancel()) return;
    else if (layout.mode === 'full') setFull(false);
    else if (opened) closeDetail();
    else if (inSettings(nav.page)) navLeaveSettings();
    else if (kbHere && nav.page.path.length) {
      if (focusOf(document.activeElement) === 'typing') (document.activeElement as HTMLElement).blur();
      else if (!layerOpen()) navBack();
    } else browse.clear();
  };
  const openSettings = () => navGo(settingsHome(shell.later), { root: true });
  const openTab = (tab: string) => navGo(settingsTab(tab, shell.later), { root: true });
  const pickModel = () => openTab('AI 功能');
  const splitFits = layoutWith(sidebarWanted, true).mode === 'split';
  const browse = useBrowse({ feed, items: fresh, nav: itemNav, here, listed, splitFits, mode: layout.mode, motion, closeDetail });
  const picking = usePicking({ items, here, listed, detail: itemNav.detail, browse });
  const picked = picking.picked;
  useMarquee(listScroller, listed ? here : null, picking.box);
  // 点到详情里：列表选中的灰块淡一档；点回列表、按 ↑↓ 恢复
  const [inDetail, setInDetail] = useState(false);
  // 多选着详情里是叠起来的卡片，不算打开了哪一条（不自己标读过）
  const marks = useMarks(shell, feed, picked.length ? null : itemNav.detail);
  const inView = typeof scope.category === 'number' ? withChildren(scope.category, categories.list ?? []) : scope.category;
  const view = { ...scope, source: sourceId, listed, trash: binned, category: inView };
  const bin = useTrash({ shell, feed, nav: itemNav, here, view, browse, closeDetail });
  const filing = useFiling({
    shell,
    feed,
    categories,
    counts: categoryCounts,
    onPeek: peek.hold,
    onTrash: (targets) => void bin.trash(targets, false),
    away: scope.category === 'none' ? bin.take : undefined,
    onKb: openSaveToLibrary,
    dragIds: picking.dragIds,
  });
  const findNote = findNotes(shell, categories, filing, browse.reach);
  const emptyCategory = category === null || !categories.list ? undefined : category === 'none' ? category : (categories.byId.get(category) ?? 'gone');
  const searchData = useSearchData(shell, collected, categories, authors, sourceId);
  const { listKey, showMenu, rowActions, pickedRun, chosen } = itemActions({
    ...{ shell, items, listed, detail: itemNav.detail, browse, picking, marks, filing, bin, openAuthor, closeDetail, pickModel },
    semantic: searchData.data.semantic,
    onStep: () => setInDetail(false),
    later: shell.later,
  });
  const chooseFilter = (choice: FilterChoice) => {
    const next = choice === 'all' ? undefined : choice;
    if (next === filter) return;
    picking.clear();
    // 换了筛选从头看
    forgetPlace(placeOf(here, next));
    browse.refilter();
    keepFilter(next);
  };
  // ⌘Z、菜单栏「撤销」：焦点在输入框里是输入框自己的撤销（外框菜单栏的「撤销」点了也走这里）
  const key = useKeyText();
  const undo = () => (focusOf(document.activeElement) === 'typing' ? void document.execCommand('undo') : void bin.undo());
  // ⌘A、菜单栏「全选」：焦点在输入框里是全选打的字，不然选上列表里装着的全部
  const selectAll = () => (focusOf(document.activeElement) === 'typing' ? void document.execCommand('selectAll') : void picking.selectAll());
  // ⌘F：先放好这一页的条件（废纸篓、作者目录、设置没有，搜全部）；⇧⌘F：什么都不放
  const find = () => openSearch(queryHere(nav.page) ?? BLANK);
  const findAll = () => openSearch(BLANK);
  const sidebarShown = layout.sidebar === 'open' || peek.state === 'in';
  const run = { toggleSidebar, toggleFull, back: () => navBack(), forward: () => navForward(),
    openSettings, openAdvanced: () => openAdvanced(shell), undo, selectAll, find, findAll, commandPalette: openCommandPalette, help: openShortcuts, escape,
    list: kbHere ? stepEntry : listKey };
  useWindowCommands(shell, { ...run, reach: browse.reach }, {
    sidebar: sidebarShown,
    full: layout.mode === 'full',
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

  const at = { settings: settings !== null, inbox: inboxHere, kb: kbHere, directory };
  const listCount = listed && author === null && items.status === 'ready' && items.counted && !picked.length ? items.total : undefined;
  const kbTotal = useKbCount(shell, kbHere, nav.page.path);
  const counts = { inbox: inbox.links.length, kb: kbTotal, directory: authors.list?.length, list: listCount };
  const pane = paneOf(at, source.look, counts);
  const titleHere = !listed || collected.size > 0 || trash || category !== null || author !== null || search ? titleOf(nav.page) : '';

  // 纸（设置「外观」）：铺在 .win 上那一层，和纸透不透出玻璃
  const paper = usePaperLook();
  const style = {
    '--list-w': layout.mode === 'split' || layout.mode === 'full' ? `${layout.list}px` : '100%',
    '--detail-w': `${layout.detail}px`,
    '--paper-layer': paper.layer,
  } as CSSProperties;
  noteSettingsTab(nav.page);

  return (
    <div
      ref={win}
      className="win"
      data-sidebar={layout.sidebar}
      data-detail={layout.mode}
      data-peek={peek.state ?? undefined}
      data-inactive={active ? undefined : ''}
      data-paper-see={paper.seeThrough || undefined}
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
        trashed={trashed}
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
          key={here}
          className={pane.className}
          scrollerRef={listScroller}
          aside={
            listed &&
            tweets &&
            !ranked(scope) && (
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
                onJump={browse.jumpTo}
                eyeOffset={() => browse.list.current?.eyeOffset() ?? null}
              />
            )
          }
          // 资料卡在列表最上面（装着的这一段从第一条开始）时，它滚上去以后才写标题
          titleAfter={listed && viewedAuthor && items.start === 0 && !picked.length ? '[data-author-head]' : undefined}
          title={
            listed && picked.length ? (
              `已选 ${picked.length} 条`
            ) : settings ? (
              settingsTitle(nav.page, settings)
            ) : kbHere && crumbed(nav.page.path) ? (
              <KnowledgeCrumbs shell={shell} path={nav.page.path} />
            ) : listed && viewedAuthor ? (
              <>
                <Avatar src={viewedAuthor.avatar} name={viewedAuthor.name} seed={viewedAuthor.handle} size="sm" />
                <span className="tb-h-name" data-content="">
                  {viewedAuthor.name}
                </span>
              </>
            ) : (
              titleHere
            )
          }
          count={pane.count}
          right={paneTools({
            listed, picked, pickedRun, directory, filtering: !trash && collected.size > 0, source, later: shell.later, unread: unreadHere,
            kb: kbHere && { shell, path: nav.page.path },
            filter, onFilter: chooseFilter, searching: search !== null, findKey: key('find'), onFind: find,
          })}
          left={<ListLeft nav={nav} settings={settings !== null} titleOf={titleOf} onSidebar={toggleSidebar} />}
        >
          {online === false && !settings && <OfflineNote shell={shell} />}
          {settings ? (
            <SettingsPage shell={shell} tab={settings} page={nav.page} online={online} />
          ) : inboxHere ? (
            <InboxPage shell={shell} inbox={inbox} />
          ) : kbHere ? (
            <KnowledgePages shell={shell} path={nav.page.path} reach={browse.reach} items={SOURCES.find((one) => collected.has(one.id))?.id ?? sourceId} />
          ) : directory ? (
            <AuthorDirectory authors={authors} word={source.authorWord ?? '作者'} onOpen={(one) => navGo(authorPage(sourceId, one.id))} />
          ) : (
            <ItemList
              key={shown.place}
              ref={browse.list}
              state={items}
              source={source}
              categoriesOf={(ids) => shownCategories(ids, categories.list ?? [])}
              selectedId={browse.selectedId}
              picked={picking.pickedIds}
              quiet={inDetail && detailItem !== null}
              onOpen={picking.click}
              actions={rowActions}
              onMenu={(item, at, ring) => showMenu(picking.targets(item), at, ring)}
              filter={search ? undefined : filter}
              marks={searchMarks}
              empty={listEmpty({ search, trash, category: emptyCategory, pathOf: categories.pathOf, find: findNote, source: sourceId, word: source.word })}
              header={
                search ? (
                  <SearchAuthors authors={searchData.data.authors} q={search.q} onOpen={(from, id) => navGo(authorPage(from, id))} />
                ) : trash ? (
                  items.total > 0 && <TrashNote onEmpty={() => void bin.empty()} />
                ) : scope.category === 'none' || (scope.category !== undefined && (filter || (items.status === 'ready' && items.total > 0))) ? (
                  findNote(scope.category === 'none' ? undefined : scope.category)
                ) : viewedAuthor ? (
                  <AuthorProfile
                    author={viewedAuthor}
                    profile={profile}
                    filter={filter}
                    count={items.status === 'ready' ? items.total : null}
                    onPin={authors.pin}
                    onOpenHome={(url) => shell.openLink(url)}
                  />
                ) : null
              }
              onViewing={onViewing}
              place={shown.place}
            />
          )}
        </Pane>
        <div className="scrim" onClick={closeDetail} />
        <Divider list={layout.list ?? 0} detail={layout.detail} original={original} sidebar={layout.sidebar} onDragging={setDragging}
          onWant={want(original, (layout.list ?? 0) + layout.detail)} />
        <DetailPane
          shell={shell}
          shown={motion.shown}
          hits={items.hits}
          marks={detailMarks}
          pane={motion.pane}
          inner={motion.inner}
          open={opened !== null}
          mode={layout.mode}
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
          picked={picked.length ? { count: picked.length, body: <PickedStack items={picked} run={pickedRun} /> } : null}
          findFile={(name) => items.items.find((one) => one.file?.name.replace(/\.[^.]+$/, '') === name)}
          onOpenFile={(one) => (browse.open(one.id), browse.list.current?.reveal(one.id))}
          onKb={shell.later ? (one) => openSaveToLibrary([one]) : undefined}
          onRetry={(one) => retryItems(shell, [one])}
        />
      </main>
      <DropVeil shell={shell} reach={browse.reach} />
      <SwipeNav can={(dir) => canGo(nav, dir)} go={(dir) => (dir === 'back' ? navBack() : navForward())} />
      {filing.dragLayer}
      <ImageViewer shell={shell} />
      {shell.later && <SaveSheet shell={shell} openSettings={openTab} />}
      {shell.later && <ProgressSheet shell={shell} openSettings={openTab} openPage={(path) => navGo(kbPage(path))} />}
      <SearchPanel shell={shell} data={searchData.data} names={searchData.names} fallbackSource={sourceId} />
      <CommandPalette
        {...commandPaletteProps({ shell, source: sourceId, chosen, sidebarShown, collected, authors: searchData.data.authors, categories, tallies, listKey, toggleSidebar, openSettings, reach: browse.reach })}
      />
      <PartsLayer />
    </div>
  );
}
