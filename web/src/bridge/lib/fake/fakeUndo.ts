// 假外框的撤销记录（照后台 app/Sources/Agent/Library/UndoLog.swift，第 15 张工单）：每做一个能撤的操作，比一比做之前和做之后，
// 记下怎么改回去，回一个撤销编号。只改回当时动过的那几样（标星只改回星标，放进分类只拿出那一个分类），别的后来又改过的不碰。
// 最多记 100 步；撤过的扔掉（再撤回 410）；删掉的分类名字被别的分类用了，回 409，这一步留着。彻底删除了的那几条从记录里拿掉。
import type { Category } from '../categoryProtocol';
import type { WireItem } from '../protocol';
import { treeOrder } from './fakeCategories';
import type { FakeReply } from './fakePages';

const MAX_UNDO = 100;

/** 一条改回去要改的：原来的已读、星标、在不在废纸篓，要放回、要拿出的分类 */
interface Back {
  read?: boolean;
  starred?: boolean;
  withheld?: boolean;
  trashed?: boolean;
  archived?: string;
  add: number[];
  remove: number[];
}

interface Step {
  /** 不是标记、分类那几样的：撤的时候叫它，它回改回去以后的收藏、变了的那几条 */
  custom?: (now: FakeState) => { items: WireItem[]; changed: number[] };
  items: Map<number, Back>;
  /** 新建的分类：撤的时候删掉 */
  created: number[];
  /** 删掉的分类：撤的时候照原来的位置放回去 */
  removed: { category: Category; at: number }[];
  /** 删掉上一层时升上来的子分类：撤的时候收回去（又挪到别处去了的不动） */
  lifted: { id: number; parent: number }[];
}

export interface FakeState {
  items: WireItem[];
  categories: Category[];
}

export interface UndoAnswer extends FakeReply {
  state?: FakeState;
  changed?: number[];
}

export function createUndoLog() {
  const steps: { id: number; step: Step }[] = [];
  let last = 0;

  /** 比一比做之前和做之后（ids 是这一下动过的那几条），记一步；什么都没变回 null */
  function record(before: FakeState, after: FakeState, ids: readonly number[]): number | null {
    const items = new Map<number, Back>();
    for (const id of ids) {
      const was = before.items.find((item) => item.id === id);
      const now = after.items.find((item) => item.id === id);
      if (!was || !now) continue;
      const back: Back = { add: [], remove: [] };
      if ((was.read ?? false) !== (now.read ?? false)) back.read = was.read ?? false;
      if ((was.starred ?? false) !== (now.starred ?? false)) back.starred = was.starred ?? false;
      if ((was.withheld ?? false) !== (now.withheld ?? false)) back.withheld = was.withheld ?? false;
      if ((was.trashed ?? false) !== (now.trashed ?? false)) {
        back.trashed = was.trashed ?? false;
        back.archived = was.archived;
      }
      back.add = (was.categories ?? []).filter((one) => !(now.categories ?? []).includes(one));
      back.remove = (now.categories ?? []).filter((one) => !(was.categories ?? []).includes(one));
      const marked = [back.read, back.starred, back.withheld, back.trashed].some((one) => one !== undefined);
      if (marked || back.add.length || back.remove.length) items.set(id, back);
    }
    const created = after.categories.filter((one) => !before.categories.some((was) => was.id === one.id)).map((one) => one.id);
    const removed = before.categories.flatMap((category, at) => (after.categories.some((now) => now.id === category.id) ? [] : [{ category, at }]));
    const left = new Set(after.categories.map((one) => one.id));
    const lifted = before.categories.flatMap((one) =>
      one.parent !== null && !left.has(one.parent) && left.has(one.id) ? [{ id: one.id, parent: one.parent }] : [],
    );
    if (items.size === 0 && created.length === 0 && removed.length === 0) return null;
    last += 1;
    steps.push({ id: last, step: { items, created, removed, lifted } });
    if (steps.length > MAX_UNDO) steps.splice(0, steps.length - MAX_UNDO);
    return last;
  }

  /** 记一步别的：custom 是怎么撤 */
  function recordCustom(custom: NonNullable<Step['custom']>): number {
    last += 1;
    steps.push({ id: last, step: { custom, items: new Map(), created: [], removed: [], lifted: [] } });
    if (steps.length > MAX_UNDO) steps.splice(0, steps.length - MAX_UNDO);
    return last;
  }

  /** 撤这一步 */
  function undo(id: number, now: FakeState): UndoAnswer {
    const at = steps.findIndex((one) => one.id === id);
    if (at < 0) return { status: 410, body: { error: '这一步已撤销，或已超出可撤销的范围' } };
    const { custom, items, created, removed, lifted } = steps[at]!.step;
    if (custom) {
      const back = custom(now);
      steps.splice(at, 1);
      return { status: 200, body: { changed: back.changed, categories: false }, state: { items: back.items, categories: now.categories }, changed: back.changed };
    }
    const taken = removed.find(({ category }) => now.categories.some((one) => one.name === category.name && one.id !== category.id));
    if (taken) return { status: 409, body: { error: `已有名为「${taken.category.name}」的分类` } };
    let categories = now.categories.filter((one) => !created.includes(one.id));
    for (const { category, at: where } of removed) {
      if (categories.some((one) => one.id === category.id)) continue;
      categories = [...categories.slice(0, where), category, ...categories.slice(where)];
    }
    const home = (one: Category) => (one.parent === null ? lifted.find((child) => child.id === one.id)?.parent : undefined);
    const homed = categories.map((one) => ({ ...one, parent: home(one) ?? one.parent }));
    categories = treeOrder(homed.map((one) => (homed.some((top) => top.id === one.parent) ? one : { ...one, parent: null })));
    const order = (ids: number[]) => categories.map((one) => one.id).filter((one) => ids.includes(one));
    const changed = new Set<number>();
    const next = now.items.map((item) => {
      const back = items.get(item.id);
      const stripped = (item.categories ?? []).filter((one) => !created.includes(one));
      if (!back && stripped.length === (item.categories ?? []).length) return item;
      changed.add(item.id);
      if (!back) return { ...item, categories: stripped };
      const kept = stripped.filter((one) => !back.remove.includes(one));
      return {
        ...item,
        ...(back.read === undefined ? {} : { read: back.read }),
        ...(back.starred === undefined ? {} : { starred: back.starred }),
        ...(back.withheld === undefined ? {} : { withheld: back.withheld }),
        ...(back.trashed === undefined ? {} : { trashed: back.trashed, archived: back.archived }),
        categories: order([...kept, ...back.add]),
      };
    });
    steps.splice(at, 1);
    const touched = created.length > 0 || removed.length > 0;
    return { status: 200, body: { changed: [...changed], categories: touched }, state: { items: next, categories }, changed: [...changed] };
  }

  /** 这几条彻底删掉了：记录里不再有它们；只跟它们有关的那几步整步扔掉 */
  function forget(gone: readonly number[]) {
    for (let i = steps.length - 1; i >= 0; i -= 1) {
      const { step } = steps[i]!;
      for (const id of gone) step.items.delete(id);
      if (!step.custom && step.items.size === 0 && step.created.length === 0 && step.removed.length === 0) steps.splice(i, 1);
    }
  }

  return { record, recordCustom, undo, forget };
}
