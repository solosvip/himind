// 图片墙上点开的那张是第几张、前后是哪几张（图片页第 01 张）。工具栏写「3 / 60」；一共几张还没数好时只写第几张。
import type { Item } from '../../bridge';
import type { FeedState } from '../../item-list';

export function photoAt({ items, start, total, counted }: FeedState, item: Item | null) {
  const row = item ? items.findIndex((one) => one.id === item.id) : -1;
  const at = row < 0 ? 0 : start + row;
  return {
    item,
    at,
    total: counted ? total : start + items.length,
    // 先备的在前：下一张最可能要看
    near: row < 0 ? [] : [items[row + 1], items[row - 1], items[row + 2]],
    title: row < 0 ? '' : counted ? `${at + 1} / ${total}` : `${at + 1}`,
  };
}
