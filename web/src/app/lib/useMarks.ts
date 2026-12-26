// 标已读、标星（第 1 段第 12 张工单，照新原型 行为.js 的 star、toggleRead 和 外壳.js 的 openDetail）：
// - 点的那一下先改列表里装着的这一份（feed.patch），星星马上亮；再告诉后台，后台说没标上就改回去、提示条说为什么。
// - 几条一起：都标过星了才是「取消标星」，有一条没标就是都标上（已读、未读一样）。
// - 打开一条就算读过（进列表时自动打开的也算，看见了就是读过）；停不到 0.7 秒就换走的不算，用方向键一路按下去不会全被标掉。
//   打开以后自己标过读没读（按 U、菜单里点）的，到点不再自动标：点开马上按 U 标成未读，就一直是未读（待定第 39 张）。
//   自动标的不出提示条，标不上也不说（下回打开再标），也不进撤销记录（quiet：翻几十条不会把能撤的挤掉）。
// - 不给其他 AI 看（知识库第 07 张）也从这里标：都标过了才是允许。
// - 自己点的标星、标读进撤销记录（第 15 张工单，undo 模块）：结果就在眼前，不出提示条；⌘Z 撤，提示条说撤的是哪条。
import { useEffect, useRef } from 'react';
import type { Item, Mark, Shell } from '../../bridge';
import { findItem, type ItemsFeed } from '../../item-list';
import { showToast } from '../../parts';
import { nameOf, recordUndo } from '../../undo';

/** 打开多久算读过 */
export const READ_AFTER_MS = 700;

export function useMarks(shell: Shell, feed: ItemsFeed, openId: number | null) {
  const latest = useRef(feed);
  latest.current = feed;
  const open = useRef(openId);
  open.current = openId;
  /** 这一回打开以后，用户自己标过开着的这条读没读 */
  const touched = useRef(false);

  async function mark(items: readonly Item[], change: Mark, quiet = false) {
    if (items.length === 0) return;
    const ids = items.map((item) => item.id);
    if (!quiet && change.read !== undefined && open.current !== null && ids.includes(open.current)) touched.current = true;
    latest.current.patch(ids, change);
    const result = await shell.mark(ids, change, { quiet });
    if (result.ok) {
      const label = change.withheld !== undefined ? (change.withheld ? '不给其他 AI 看' : '允许其他 AI 看')
        : change.starred !== undefined ? (change.starred ? '标星' : '取消标星') : change.read ? '标为已读' : '标为未读';
      if (!quiet) recordUndo({ label: label + nameOf(items), items: ids, steps: [result.value.undo] });
      // 列表上看不出变了，说一声
      if (change.withheld !== undefined) showToast(change.withheld ? '其他 AI 将无法查阅此内容' : '其他 AI 可以查阅此内容', { icon: change.withheld ? 'lock' : 'check' });
      return;
    }
    // 没标上：改回原来的样子
    for (const item of items) latest.current.patch([item.id], { read: item.read, starred: item.starred, withheld: item.withheld });
    if (!quiet) showToast(result.reason === 'offline' ? '无法连接后台，未能标记' : `标记失败：${result.message}`, { icon: 'alert' });
  }

  const toggleStar = (items: readonly Item[]) => void mark(items, { starred: !items.every((item) => item.starred) });
  const toggleRead = (items: readonly Item[]) => void mark(items, { read: !items.every((item) => item.read) });

  const toggleWithheld = (items: readonly Item[]) => void mark(items, { withheld: !items.every((item) => item.withheld) });

  const act = useRef(mark);
  act.current = mark;
  useEffect(() => {
    touched.current = false;
    if (openId === null) return;
    const timer = setTimeout(() => {
      // 到点时再看一眼：这一会儿自己标过、别处已经标了，就不再标
      if (touched.current) return;
      const item = findItem(latest.current.snapshot(), openId);
      if (item && !item.read) void act.current([item], { read: true }, true);
    }, READ_AFTER_MS);
    return () => clearTimeout(timer);
  }, [openId, feed]);

  return { toggleStar, toggleRead, toggleWithheld };
}
