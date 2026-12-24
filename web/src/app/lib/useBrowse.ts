// 列表里选中哪一条、换着看（DESIGN.md「交互」键盘、进列表默认打开一条；第 1 段第 09 张工单第四段）：
// - 选中的那条垫灰块：详情开着的那条；关上详情还选着。换一页清掉（回来时开着哪条由导航摆回，摆回的那条也选着，关上详情还选着）。
// - ↑↓ / J K（listKeys.ts 认键）：换到下一条、上一条，滚进眼里（长列表的 reveal：停在第一条的位置，或露出下沿）；
//   卡片墙上（图文，第 32 张工单）↑↓ 去同一列正下方、正上方那张（列表的 vertical），J K 照旧按时间；
//   详情开着就跟着换（铺满、一栏盖着时也是），关着只挪灰块。什么都没选时，第一下选中眼前那一条。
//   多选着按（第 16 张工单）：从上一次点的那条（key 的 from）走，退回只选一条。
//   选着的那条不在装着的这一段里（滚远了、这一段挪走了），先装以它为中心的一段再走；等着时点了别的一条、又按了一下、换了页，这一回作废。
// - 空格开关详情，↩ 打开选中的那条（都没选就是眼前那一条）。详情关着时再按 Esc，灰块也清掉（clear）。
// - 第一次进一个列表（导航说是新来的）、数据要到了：打开第一条，直接摆好、不滑进来；窗口窄到一次只显示一栏时不开，列表空着也不开。
// - 从铺满、一栏盖着退回来：列表滚到在详情里翻到的那一条。
// - 开着时换一条，详情里旧的往一边淡出、新的从另一边进来：往下换从下面来，往上换从上面来（useDetailMotion 的 swap）。
// - 时间轴跳到一段（jumpTo）：数据装好那一段的开头，它停在第一条的位置；等着时换了页就算了。选中的不变。
// - ⌘K 打开搜到的一条（reach，第 19 张工单）：先到它那一页（App 去），这一页的数据到了再打开它、装以它为中心的一段，滚到它露在眼里
//   （新原型 跳来的那条露在列表里.js，和邮件从搜索结果打开一样）；等着时又换了页，这一回作废。
// - 详情里点了相近的另一条（follow，GitHub这条线第 10 张）：还在这一页，详情换成它，工具栏出「‹」退回来，前进后退也认（nav 的 trail）。
//   这张列表里有它就选中、滚到露着；没有（不在这个分类里、筛掉了）列表不动，这时按 ↑↓ 从列表里最后看的那条接着走。
// - 换了页：数据那头还没去成的（跳到一段、↑↓ 接着走）都作废（feed.cancel），回话回来也不换上：回来时还是原来看到的地方。
// - 换了筛选（全部、未读、星标，第 12 张工单）等于换了一张列表（新的 feed），从头看：详情开着的换成新列表的第一条（新列表空着就关上），
//   关着的照旧关着（照新原型 外壳.js 的 refilter）。
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import type { Item } from '../../bridge';
import type { FeedState, ItemListHandle, ItemsFeed } from '../../item-list';
import { navBeforeTrail, navFollow, navOpen, type NavState } from '../../nav';
import { tokenMs } from '../../parts';
import type { Layout } from './layout';
import type { ListKey } from './listKeys';

export interface BrowseInput {
  feed: ItemsFeed;
  items: FeedState;
  nav: NavState;
  /** 这一页的名字（pageKey） */
  here: string;
  /** 这一页是不是一个列表（设置、作者目录不是） */
  listed: boolean;
  /** 开着详情时放不放得下两栏并排 */
  splitFits: boolean;
  mode: Layout['mode'];
  motion: { place(): void; swap(dir: number): void };
  closeDetail(): void;
  /** ↑↓、← → 到头了，再没有下一条 */
  edge(dir: 1 | -1): void;
}

export function useBrowse({ feed, items, nav, here, listed, splitFits, mode, motion, closeDetail, edge }: BrowseInput) {
  const list = useRef<ItemListHandle>(null);
  const [cursor, setCursor] = useState<{ page: string; id: number } | null>(null);
  const viewing = useRef<number | null>(null);
  const selectedId = nav.detail ?? (cursor?.page === here ? cursor.id : null);

  // 照数据眼下装着的这一段找（不照上次画的）：刚装好以它为中心的一段、画面还没换上时也找得到
  const rows = () => feed.snapshot().items;
  const indexOf = (id: number) => rows().findIndex((one) => one.id === id);

  function open(id: number) {
    setCursor({ page: here, id });
    // 告诉数据要去这一条（它就在装着的这一段里）：还在路上的前一回作废，回来了也不把列表换走
    void feed.goTo(id);
    if (nav.detail !== null && nav.detail !== id && mode !== 'none') {
      const [from, to] = [indexOf(nav.detail), indexOf(id)];
      motion.swap(from < 0 || to < 0 ? 0 : Math.sign(to - from));
    }
    navOpen(id);
  }

  /** eye：按眼睛看到的走（卡片墙上的 ↑↓：同一列正下方、正上方那张）；一行一行的列表没有这一说，和按时间一样 */
  function step(dir: 1 | -1, again = false, start?: number, eye = false) {
    const from = start ?? selectedId ?? viewing.current;
    if (from === null) return;
    const at = indexOf(from);
    if (at < 0) {
      // 装好了接着走：还是从同一页的同一条走才算（等着时点了别的、换了页，这一回作废）
      if (!again) void feed.goTo(from).then((found) => act.current.resume(here, from, dir, eye, found));
      return;
    }
    const first = selectedId === null && start === undefined;
    const vertical = eye && !first ? list.current?.vertical : undefined;
    const below = vertical ? vertical(from, dir) : undefined;
    const to = below === undefined ? rows()[first ? at : at + dir] : below === null ? undefined : rows().find((one) => one.id === below);
    if (!to) {
      const { start, total } = feed.snapshot();
      const next = start + at + dir;
      if (next < 0 || next >= total) edge(dir);
      return;
    }
    if (nav.detail !== null) open(to.id);
    else setCursor({ page: here, id: to.id });
    // 铺满时列表藏着、压得很窄，不在那里白算一遍行高：退回分栏时再滚（下面那个 effect）
    if (mode !== 'full') list.current?.reveal(to.id);
  }

  function openSelected() {
    const id = selectedId ?? viewing.current;
    if (id === null) return;
    open(id);
    list.current?.reveal(id);
  }

  /** from：从这一条走（多选着时是上一次点的那条），不写是选中的那条 */
  function key(which: ListKey, from?: number) {
    if (!listed) return;
    if (which === 'next' || which === 'down') step(1, false, from, which === 'down');
    else if (which === 'prev' || which === 'up') step(-1, false, from, which === 'up');
    else if (which === 'toggle') {
      if (nav.detail !== null) closeDetail();
      else openSelected();
    } else if (nav.detail === null) openSelected();
  }

  function resume(page: string, from: number, dir: 1 | -1, eye: boolean, found: boolean) {
    if (page === here && (selectedId ?? viewing.current) === from) step(dir, true, found ? undefined : (listedLast.current ?? undefined), eye);
  }

  /** 点到过的相近的那几条：退回来时不在这张列表里的，先照它画，不等后台 */
  const passed = useRef(new Map<number, Item>());
  /** 开着的一条里点了相近的另一条 */
  function follow(from: Item, to: Item) {
    passed.current.set(from.id, from).set(to.id, to);
    navFollow({ from: { id: from.id, name: from.lead }, to: to.id });
  }
  function cross(id: number) {
    feed.hold(id, passed.current.get(id));
    motion.swap(0);
    if (indexOf(id) >= 0 && mode !== 'full') list.current?.reveal(id);
  }

  function jumpTo(until: Date) {
    const page = here;
    void feed.goToTime(until).then((id) => id !== null && act.current.land(page, id));
  }

  function land(page: string, id: number) {
    if (page === here) list.current?.reveal(id, true);
  }

  const act = useRef({ resume, land, cross });
  act.current = { resume, land, cross };
  useEffect(() => navBeforeTrail((id) => act.current.cross(id)), []);

  /** 选中过的、在这张列表里的最后一条 */
  const listedLast = useRef<number | null>(null);
  useEffect(() => {
    if (selectedId !== null && indexOf(selectedId) >= 0) listedLast.current = selectedId;
  }, [selectedId, items.items]);

  const [reaching, setReaching] = useState<{ page: string; id: number } | null>(null);
  const reach = (page: string, id: number) => setReaching({ page, id });

  // 换一页：选中的清掉（画出来之前就清，不闪一下）；详情开着的那条（打开的、导航摆回来的）记成选中，关上详情还选着
  const wasHere = useRef(here);
  useLayoutEffect(() => {
    const moved = wasHere.current !== here;
    wasHere.current = here;
    if (moved) feed.cancel();
    if (nav.detail !== null) setCursor({ page: here, id: nav.detail });
    else if (moved) setCursor(null);
  }, [here, nav.detail, feed]);

  // 第一次来、数据到了：打开第一条（直接摆好），或者说定了不开
  const first = items.items[0]?.id ?? null;
  const ready = items.status === 'ready';
  useLayoutEffect(() => {
    if (!nav.fresh || !listed || !ready) return;
    if (first !== null && splitFits) {
      motion.place();
      setCursor({ page: here, id: first });
      navOpen(first);
    } else navOpen(null);
  }, [nav.fresh, listed, ready, first, splitFits, here, motion]);

  // ⌘K 打开的那条：到了那一页、数据到了再开（写在「第一次来打开第一条」后面：两件一起时开的是它）
  useLayoutEffect(() => {
    if (!reaching || !ready) return;
    setReaching(null);
    if (reaching.page !== here) return;
    const { id } = reaching;
    setCursor({ page: here, id });
    navOpen(id);
    void feed.goTo(id).then((found) => found && act.current.land(here, id));
  }, [reaching, ready, here, feed]);

  // 从铺满、盖着的一栏退回来：翻到的那一条露在列表里（列表换宽度的动画放完再看一次）
  const was = useRef(mode);
  useEffect(() => {
    const before = was.current;
    was.current = mode;
    if ((before !== 'full' && before !== 'overlay') || mode === before || selectedId === null) return;
    const id = selectedId;
    const show = () => list.current?.reveal(id);
    const frame = requestAnimationFrame(show);
    const timer = setTimeout(show, tokenMs('--t-layout') + 60);
    return () => {
      cancelAnimationFrame(frame);
      clearTimeout(timer);
    };
  }, [mode, selectedId]);

  const onViewing = useCallback(
    (id: number) => {
      viewing.current = id;
      feed.viewing(id);
    },
    [feed],
  );

  const clear = () => setCursor(null);
  /** 只挪灰块（详情关着时，选着的那条移到废纸篓了：挪到下一条） */
  const select = (id: number | null) => setCursor(id === null ? null : { page: here, id });

  // 换筛选：新列表要到了再定开哪条（换的那一下 feed 已经是新的、还在装）
  const refiltering = useRef(false);
  function refilter() {
    refiltering.current = nav.detail !== null;
    if (nav.detail === null) setCursor(null);
  }
  useLayoutEffect(() => {
    if (!refiltering.current || !ready) return;
    refiltering.current = false;
    if (first === null) {
      // 不写成 return closeDetail()：它回的东西会被当成收尾的函数去调
      closeDetail();
      return;
    }
    setCursor({ page: here, id: first });
    if (first !== nav.detail) motion.swap(0);
    navOpen(first);
    // 只等新列表要到这一下；nav.detail、closeDetail 跟着变不算
  }, [feed, ready, first]);

  return { list, selectedId, open, onViewing, key, clear, select, jumpTo, refilter, reach, follow };
}
