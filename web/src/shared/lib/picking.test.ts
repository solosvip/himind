// 多选算得对（照新原型的检查 多选.js 改写过来：公众号那张列表换成 X 的，第几条对第几条）
import { expect, test } from 'vitest';
import { all, backToOne, boxed, NOTHING, pickOne, range, toggle, within } from './picking';

const order = [10, 11, 12, 13, 14, 15, 16, 17, 18, 19];
const at = (picked: { ids: readonly number[] }) => picked.ids.map((id) => order.indexOf(id));

test('⌘ 点加一条、⇧ 点从上一次点的连过来，⌘ 点过的不丢；再 ⇧ 点别处，连的那一段跟着换', () => {
  let p = pickOne(order[0]!);
  p = toggle(p, order[4]!, order);
  expect(at(p)).toEqual([0, 4]);
  p = range(p, order[7]!, order);
  expect(at(p)).toEqual([0, 4, 5, 6, 7]);
  // 防：再 ⇧ 点时上一段没缩回去
  p = range(p, order[5]!, order);
  expect(at(p)).toEqual([0, 4, 5]);
  p = toggle(p, order[2]!, order);
  p = range(p, order[3]!, order);
  expect(at(p)).toEqual([0, 2, 3, 4, 5]);
});

test('直接点一条就从头选：再 ⇧ 点只连这一段', () => {
  let p = toggle(pickOne(order[0]!), order[6]!, order);
  p = pickOne(order[1]!);
  p = range(p, order[3]!, order);
  expect(at(p)).toEqual([1, 2, 3]);
});

test('往上 ⇧ 点也连；选着的一直照列表的先后排（防：提示条、菜单里的顺序和眼前不一样）', () => {
  let p = pickOne(order[6]!);
  p = range(p, order[3]!, order);
  expect(at(p)).toEqual([3, 4, 5, 6]);
  expect(at(toggle(pickOne(order[8]!), order[1]!, order))).toEqual([1, 8]);
});

test('⌘ 点去掉一条；什么都没选时 ⇧ 点只选那一条；上一次点的不在这张列表里也只选那一条', () => {
  expect(at(toggle(toggle(pickOne(order[1]!), order[2]!, order), order[1]!, order))).toEqual([2]);
  expect(at(range(NOTHING, order[4]!, order))).toEqual([4]);
  expect(at(range(pickOne(999), order[4]!, order))).toEqual([4]);
});

test('⇧ 点：从哪连起不变，上一次点的换成 ⇧ 点的那一头（↑↓ 从那里接着走）', () => {
  const p = range(pickOne(order[2]!), order[6]!, order);
  expect([p.anchor, p.cursor]).toEqual([order[2], order[6]]);
});

test('⌘A 全选；框选是原来的加上框到的', () => {
  expect(all(order).ids).toEqual(order);
  expect(all([]).ids).toEqual([]);
  expect(at(boxed([order[0]!], [order[5]!, order[4]!], order))).toEqual([0, 4, 5]);
  expect(at(boxed([], [order[5]!], order))).toEqual([5]);
});

test('列表变了：不在列表里的不再选着，上一次点的没了换成第一条', () => {
  const p = toggle(toggle(pickOne(order[1]!), order[3]!, order), order[5]!, order);
  const left = order.filter((id) => id !== order[5]);
  const kept = within(p, left);
  expect(at(kept)).toEqual([1, 3]);
  expect(kept.anchor).toBe(order[1]);
  // 上一次点的（第 6 条）没了：换成第一条
  expect(kept.cursor).toBe(order[1]);
  // 都在：原样（不白白重画）
  expect(within(p, order)).toBe(p);
});

test('退出多选回到哪一条：开着的还选着就是它，不然上一次点的那条，再不然第一条', () => {
  const p = toggle(toggle(pickOne(order[1]!), order[3]!, order), order[5]!, order);
  expect(backToOne(p, order[3]!)).toBe(order[3]);
  expect(backToOne(p, order[9]!)).toBe(order[5]);
  expect(backToOne({ ...p, cursor: null }, null)).toBe(order[1]);
  expect(backToOne(NOTHING, null)).toBeNull();
});

test('编号是字也一样（详情里删评论时选几条，待定第 41 张）：⌘ 点起点、⇧ 点连过去、再 ⇧ 点换一段、⌘ 点过的不丢', () => {
  const posts = ['a1', 'a2', 'a3', 'a4', 'a5', 'a6'];
  const second = toggle(NOTHING, 'a2', posts);
  expect(range(second, 'a5', posts).ids).toEqual(['a2', 'a3', 'a4', 'a5']);
  expect(range(range(second, 'a5', posts), 'a3', posts).ids).toEqual(['a2', 'a3']);
  const kept = toggle(range(second, 'a3', posts), 'a6', posts);
  expect(range(kept, 'a4', posts).ids).toEqual(['a2', 'a3', 'a4', 'a5', 'a6']);
});
