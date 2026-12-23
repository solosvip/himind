// 提示条、撤销记录里怎么叫这几条（照新原型 状态.js 的 nameOf）：一条是正文第一句的前 12 个字，加书名号；
// 几条写「 N 条」（前面带空格，接在「已把」「标星」后面）。
import type { Item } from '../../bridge';

export function nameOf(items: readonly Pick<Item, 'lead'>[]): string {
  if (items.length > 1) return ` ${items.length} 条`;
  const text = (items[0]?.lead ?? '').split('\n')[0]!.trim();
  return `「${text.length > 12 ? `${text.slice(0, 12)}…` : text}」`; // 省略号例外：截断的长文
}
