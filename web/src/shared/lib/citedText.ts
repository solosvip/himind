// 助手写的话里带着的记号（纯函数）：指着哪一条写成 [[编号]]、[[编号|原话]]，加粗写成 **字**。拆成一截截的字和出处，
// 编号对着第几条由用它的那边说（聊天按头一回说到的先后，报告按右边那一列）；对不上的记号不露。

export type Bit =
  | { kind: 'text'; text: string; strong?: boolean }
  /** n 是第几样（从 1 数），quote 是照抄的那句原话 */
  | { kind: 'cite'; n: number; quote: string | undefined };

/** 一个记号的样子，拿去拼别的规则 */
export const CITE = String.raw`\[\[([^[\]|\n]+)(?:\|((?:(?!\]\])[^\n])+))?\]\]`;
const CITES = new RegExp(CITE, 'g');
const STRONG = /\*\*([^*\n]+)\*\*/g;

/** 换掉每一个记号 */
export const replaceCites = (text: string, change: (mark: string, key: string, quote: string | undefined) => string) =>
  text.replace(CITES, (mark, key: string, quote: string | undefined) => change(mark, key.trim(), quote));

/** numberOf：这个编号是第几样，没有的回 null */
export function citedBits(text: string, numberOf: (key: string, quote: string | undefined) => number | null): Bit[] {
  const bits: Bit[] = [];
  let from = 0;
  for (const found of text.matchAll(CITES)) {
    bits.push(...wordBits(text.slice(from, found.index)));
    const quote = found[2], n = numberOf(found[1]!.trim(), quote);
    if (n !== null) bits.push({ kind: 'cite', n, quote });
    from = found.index + found[0].length;
  }
  return [...bits, ...wordBits(text.slice(from))];
}

function wordBits(text: string): Bit[] {
  const bits: Bit[] = [];
  let from = 0;
  for (const found of text.matchAll(STRONG)) {
    if (found.index > from) bits.push({ kind: 'text', text: text.slice(from, found.index) });
    bits.push({ kind: 'text', text: found[1]!, strong: true });
    from = found.index + found[0].length;
  }
  if (from < text.length) bits.push({ kind: 'text', text: text.slice(from) });
  return bits;
}

/** 只留字：记号去掉，加粗的星号也去掉 */
export const bareText = (text: string) => text.replace(CITES, '').replace(STRONG, '$1');
