// 图片墙按月分段（图片页第 01 张）：装着的这一段从新到旧，同一个月的连着的算一段。
// 不是按时间排的（按意思搜、排好的一串）不分段。「一共几张」只在这个月整个都装着时写：头尾两段可能只装了一截。
import type { Item } from '../../bridge';

export interface PhotoMonth {
  key: string;
  from: number;
  to: number;
  text: string;
  /** 这个月一共几张；只装了一截时不知道 */
  count: number | null;
}

export function photoMonths(items: readonly Item[], now: Date, whole: { head: boolean; tail: boolean }): PhotoMonth[] | undefined {
  const months: PhotoMonth[] = [];
  for (let i = 0; i < items.length; i++) {
    const at = items[i]!.savedAt;
    if (i > 0 && at.getTime() > items[i - 1]!.savedAt.getTime()) return undefined;
    const key = `${at.getFullYear()}-${at.getMonth() + 1}`;
    let last = months.at(-1);
    if (last?.key !== key) {
      const month = `${at.getMonth() + 1}月`;
      last = { key, from: i, to: i, text: at.getFullYear() === now.getFullYear() ? month : `${at.getFullYear()}年${month}`, count: null };
      months.push(last);
    }
    last.to = i + 1;
  }
  months.forEach((one, k) => {
    if ((k > 0 || whole.head) && (k < months.length - 1 || whole.tail)) one.count = one.to - one.from;
  });
  return months;
}
