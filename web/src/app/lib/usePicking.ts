// 多选（第 1 段第 16 张工单，照新原型 行为.js 的 rowClick、selectionToolbar、backToOne 和 外壳.js 的 S.on('sel')）：和访达一样。
// - 直接点一条：只选它、打开它（原来的样子）。⌘ 点：加一条、再点去掉；⇧ 点：从上一次点的连过来（算法在 shared 的 picking，评论选几条删也用它）。
//   ⌘A（菜单栏「编辑 › 全选」）：装着的这一段全选上。在列表空白处拖框（useMarquee）：框到的选上，按着 ⌘ 是加在原来的上面。
// - 选着两条以上才算多选：列表工具栏换成批量操作，详情开着时换成叠起来的卡片（Picked.tsx）；标星、标已读、放进分类、移到废纸篓
//   都对选着的那几条（targets），一次做、一次撤销（后台一次请求只记一步）。点的是没选着的那条（行上的按钮、右键、拖），只对它。
// - 退回一条：⌘ 点到只剩一条、Esc、「取消」、↑↓。留下的那条（Esc、「取消」是开着的那条，它没选着就是上一次点的那条）：
//   详情开着就打开它，关着就灰块落在它上面——列表、详情、地址说的始终是同一条。
// - 换一页清掉；列表变了（扔掉了几条、换了筛选）不在列表里的不再选着，剩一条就退回一条。
// 只管选了哪几条和退回哪一条；打开、换着看是 useBrowse 的事。
import { useLayoutEffect, useMemo, useState } from 'react';
import type { Item } from '../../bridge';
import { findItem, type FeedState, type PickHow } from '../../item-list';
import { picking, type Picked } from '../../shared';
import type { StepKey } from './listKeys';

const { all, backToOne, boxed, NOTHING, pickOne, range, toggle, within } = picking;

export interface PickingInput {
  items: FeedState;
  here: string;
  listed: boolean;
  /** 详情开着的那条 */
  detail: number | null;
  browse: {
    selectedId: number | null;
    open(id: number): void;
    select(id: number | null): void;
    key(which: StepKey, from?: number): void;
  };
}

export function usePicking({ items, here, listed, detail, browse }: PickingInput) {
  const [state, setState] = useState<{ page: string; at: Picked } | null>(null);
  const multi = listed && state?.page === here && state.at.ids.length > 1 ? state.at : null;
  const order = items.items.map((item) => item.id);

  /** 退回只选这一条（null：什么都不选） */
  function exitTo(id: number | null) {
    setState(null);
    if (id === null) {
      if (detail === null) browse.select(null);
    } else if (detail === null) browse.select(id);
    else if (id !== detail) browse.open(id);
  }

  function settle(next: Picked) {
    if (next.ids.length > 1) setState({ page: here, at: next });
    else exitTo(next.ids[0] ?? null);
  }

  /** ⌘ 点、⇧ 点从哪算起：多选着的，不然选着的那一条 */
  const start = () => multi ?? (browse.selectedId !== null ? pickOne(browse.selectedId) : NOTHING);

  function click(item: Item, how: PickHow) {
    if (how === 'one') {
      setState(null);
      browse.open(item.id);
    } else settle(how === 'toggle' ? toggle(start(), item.id, order) : range(start(), item.id, order));
  }

  /** 拖框：框到的（additive 是按着 ⌘，加在原来选着的上面）；done 是松手了 */
  function box(hit: readonly number[], additive: boolean, done: boolean) {
    const base = additive ? start().ids : [];
    const next = boxed(base, hit, order);
    // 拖着时只框到一条不退回一条（不然详情跟着手一下一下换），松手再定
    if (next.ids.length > 1) setState({ page: here, at: next });
    else if (done) settle(next);
    else setState(null);
  }

  // 换一页：清掉（回来时不再选着）
  useLayoutEffect(() => setState(null), [here]);
  // 列表变了：不在列表里的不再选着；剩一条退回它，一条都不剩就照详情、灰块原来的
  const ids = order.join();
  useLayoutEffect(() => {
    if (!state || state.page !== here) return;
    const kept = within(state.at, order);
    if (kept === state.at) return;
    if (kept.ids.length > 1) setState({ page: here, at: kept });
    else if (kept.ids.length === 1) exitTo(kept.ids[0]!);
    else setState(null);
    // 只看列表里有哪几条
  }, [ids]);

  const picked = useMemo(() => (multi ? multi.ids.flatMap((id) => findItem(items, id) ?? []) : []), [multi, items]);
  const pickedIds = useMemo(() => (multi ? new Set(multi.ids) : null), [multi]);

  return {
    /** 选着的那几条（不是多选时是空的），照列表的先后 */
    picked,
    /** 选着的编号（不是多选时 null） */
    pickedIds,
    click,
    box,
    /** ⌘A */
    selectAll: () => listed && settle(all(order)),
    /** Esc、「取消」：退回一条（不是多选时什么都不做，回 false） */
    cancel: () => {
      if (!multi) return false;
      exitTo(backToOne(multi, detail));
      return true;
    },
    /** ↑↓：从上一次点的那条走，退回一条 */
    step: (which: StepKey) => {
      const from = multi?.cursor ?? undefined;
      setState(null);
      browse.key(which, from);
    },
    /** 详情关着时打开（空格、↩）开哪一条：上一次点的那条 */
    lead: multi?.cursor ?? multi?.ids[0] ?? null,
    clear: () => setState(null),
    /** 点的是这一条：它选着就是选着的那几条，不然只是它 */
    targets: (item: Item): readonly Item[] => (pickedIds?.has(item.id) ? picked : [item]),
    /** 拖这一条：它选着就拖选着的那几条；没选着先退回只选它（和访达一样） */
    dragIds: (id: number): number[] => {
      if (pickedIds?.has(id)) return [...multi!.ids];
      if (multi) exitTo(id);
      return [id];
    },
  };
}
