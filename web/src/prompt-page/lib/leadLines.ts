// 文字那一类最上面那句大字怎么折成两行：先在标点后面断，挑两行差不多长的；顿号两边是并列的几样，有别的标点就不在它那儿断。
// 一行就放得下的不断；没有合适的标点（断了还是有一行放不下）也不断，整句交回去，由页面在词和词之间折。

/** 一个字多宽，照字号算：汉字、全角标点是 1，空格、别的字窄一些 */
const wide = (text: string) => [...text].reduce((sum, one) => sum + (one > '\u2e80' ? 1 : one === ' ' ? 0.28 : 0.56), 0);

const STOP = /[，：；。、！？]/g;
/** 在顿号断，等于两行多差出这么多个字 */
const LIST_COST = 4;

/** most：一行放得下几个字；回一行或两行，接起来和原来一字不差 */
export function leadLines(text: string, most: number): readonly string[] {
  const all = wide(text);
  if (all <= most) return [text];
  let best: { at: number; cost: number } | null = null;
  for (const stop of text.matchAll(STOP)) {
    const at = stop.index + 1, first = wide(text.slice(0, at)), second = all - first;
    if (at === text.length || first > most || second > most) continue;
    const cost = Math.abs(first - second) / 2 + (stop[0] === '、' ? LIST_COST : 0);
    if (!best || cost < best.cost) best = { at, cost };
  }
  return best ? [text.slice(0, best.at), text.slice(best.at)] : [text];
}
