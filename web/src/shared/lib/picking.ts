// 多选（第 1 段第 16 张工单，照新原型 状态.js 的 select）：和访达一样
// - ⌘ 点：加一条、再点去掉；⇧ 点：从上一次点的那条（anchor）连到这一条，加在 base 上——base 是那时已经选着的（⌘ 点过的不丢）；
//   再 ⇧ 点别处，连的那一段跟着换。直接点一条（不按键）就从头选。⌘A 全选；框选是 base 加上框到的。
// - 选着的照列表里的先后排（工具栏、菜单、提示条说「N 条」时和眼前一样）；不在这张列表里的不选。
// 这里只算选了哪几条，不碰页面。列表（编号是数）和详情里删评论时选几条（编号是字，待定第 41 张）用的是这同一份：规矩一样，不各写一份。

export interface Picked<Id = number> {
  /** 选着的，照列表的先后 */
  ids: readonly Id[];
  /** ⇧ 点从它连起：上一次 ⌘ 点、直接点的那条（⇧ 点不换它） */
  anchor: Id | null;
  /** 上一次点的那条（⇧ 点的那一头也算）：↑↓ 从它走，退出多选回到它 */
  cursor: Id | null;
  /** ⇧ 点、框选时加在它上面的：上一次 ⌘ 点、直接点时选着的 */
  base: readonly Id[];
}

export const NOTHING: Picked<never> = { ids: [], anchor: null, cursor: null, base: [] };

/** 照列表的先后排，去掉不在列表里的 */
function ordered<Id>(ids: Iterable<Id>, order: readonly Id[]): Id[] {
  const want = new Set(ids);
  return order.filter((id) => want.has(id));
}

/** 直接点一条：只选它 */
export function pickOne<Id>(id: Id): Picked<Id> {
  return { ids: [id], anchor: id, cursor: id, base: [id] };
}

/** ⌘ 点：选着的去掉，没选的加上 */
export function toggle<Id>(was: Picked<Id>, id: Id, order: readonly Id[]): Picked<Id> {
  const next = new Set(was.ids);
  if (next.has(id)) next.delete(id);
  else next.add(id);
  const ids = ordered(next, order);
  return { ids, anchor: id, cursor: id, base: ids };
}

/** ⇧ 点：从 anchor 连到这一条，加在 base 上；anchor 不在这张列表里就只选这一条 */
export function range<Id>(was: Picked<Id>, id: Id, order: readonly Id[]): Picked<Id> {
  const from = was.anchor === null ? -1 : order.indexOf(was.anchor);
  const to = order.indexOf(id);
  if (from < 0 || to < 0) return pickOne(id);
  const [lo, hi] = from < to ? [from, to] : [to, from];
  return { ids: ordered([...was.base, ...order.slice(lo, hi + 1)], order), anchor: was.anchor, cursor: id, base: was.base };
}

/** ⌘A：这张列表里的全选上 */
export function all<Id>(order: readonly Id[]): Picked<Id> {
  return { ids: [...order], anchor: order[0] ?? null, cursor: order[0] ?? null, base: [...order] };
}

/** 框选：base 加上框到的（⌘ 按着开始框时 base 是原来选着的，不按是空的） */
export function boxed<Id>(base: readonly Id[], hit: Iterable<Id>, order: readonly Id[]): Picked<Id> {
  const ids = ordered([...base, ...hit], order);
  return { ids, anchor: ids[0] ?? null, cursor: ids[0] ?? null, base };
}

/** 列表变了（扔掉了几条、装了另一段）：不在列表里的不再选着 */
export function within<Id>(was: Picked<Id>, order: readonly Id[]): Picked<Id> {
  const ids = ordered(was.ids, order);
  if (ids.length === was.ids.length) return was;
  const still = (id: Id | null) => (id !== null && ids.includes(id) ? id : (ids[0] ?? null));
  return { ids, anchor: still(was.anchor), cursor: still(was.cursor), base: ordered(was.base, order) };
}

/** 退出多选（Esc、「取消」）回到哪一条：开着的那条还选着就是它，不然上一次点的那条，再不然第一条
 *  （原来全选后按 Esc 跳到列表第一条，早滚出眼里了，按 S 标到了看不见的那条） */
export function backToOne<Id>(was: Picked<Id>, open: Id | null): Id | null {
  if (open !== null && was.ids.includes(open)) return open;
  if (was.cursor !== null && was.ids.includes(was.cursor)) return was.cursor;
  return was.ids[0] ?? null;
}
