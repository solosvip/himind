// 在提示词里找字：几个词用空格隔开，每个都要有。英文不分大小写、从词头对起（搜 arrow 不带出 narrowly），中文哪儿对上都算。
// 汉字挨着英文、数字的，打的时候空不空格都行（搜「用Excel」找得到「用 Excel」）。

/** 字里的一截：从第几个字到第几个字 */
export type Stretch = readonly [from: number, to: number];

const LETTER = /[a-z0-9]/;
/** 只换 A–Z：别的字换了大小写长短会变，位置就对不上了 */
const lower = (text: string) => text.replace(/[A-Z]+/g, (some) => some.toLowerCase());

export const termsOf = (q: string): string[] => lower(q).split(/\s+/).filter(Boolean);

/** 一个词里汉字挨着字母、数字的地方 */
const SEAM = /(?<=\p{Script=Han})(?=[a-z0-9])|(?<=[a-z0-9])(?=\p{Script=Han})/u;
const literal = (text: string) => text.replace(/[\\^$.*+?()[\]{}|]/g, '\\$&');

function spots(low: string, term: string): Stretch[] {
  const found: Stretch[] = [], head = LETTER.test(term[0]!), parts = term.split(SEAM);
  const add = (at: number, long: number) => {
    if (!head || !LETTER.test(low[at - 1] ?? '')) found.push([at, at + long]);
  };
  if (parts.length > 1) {
    for (const one of low.matchAll(new RegExp(parts.map(literal).join(' ?'), 'g'))) add(one.index, one[0].length);
  } else for (let at = low.indexOf(term); at >= 0; at = low.indexOf(term, at + term.length)) add(at, term.length);
  return found;
}

/** 这几个词在哪几处，从前到后，不重叠 */
export function hitsIn(text: string, terms: readonly string[]): Stretch[] {
  if (!terms.length) return [];
  const low = lower(text), found = terms.flatMap((term) => spots(low, term)).sort((a, b) => a[0] - b[0] || b[1] - a[1]);
  let end = 0;
  return found.filter(([from, to]) => from >= end && (end = to));
}

/** 每个词都有 */
export const hasAll = (text: string, terms: readonly string[]): boolean => {
  const low = lower(text);
  return terms.every((term) => spots(low, term).length > 0);
};

/** 断得开的地方：空格，中文的句读和收尾的标点 */
const BREAK = /[\s，。！？；：、）】」』》〉”’…]+/;

/** 要露出 at 这一处，从哪个字写起：往前带几个词，从行首、整词、一小句的开头开始 */
export function leadIn(text: string, at: number, back = 34): number {
  const from = Math.max(0, at - back), line = text.lastIndexOf('\n', at - 1) + 1;
  if (line >= from) return line;
  const gap = BREAK.exec(text.slice(from, at));
  return gap ? from + gap.index + gap[0].length : from;
}
