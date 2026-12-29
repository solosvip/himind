// 一份字滚到了第几行、换成另一份时那一行在哪（提示词第 08 张）：照原文的换行一行行数，空着的不算。
// 译文是一行对一行的，行数一样时就是同一行；不一样的照比例找差不多的那一行。

/** 停在哪：第几行，露到这一行的几成，一共几行 */
export interface LineAt {
  line: number;
  part: number;
  count: number;
}

/** 每一行头一个字在哪 */
function headsIn(text: HTMLElement): (readonly [Text, number])[] {
  const heads: (readonly [Text, number])[] = [], walk = document.createTreeWalker(text, NodeFilter.SHOW_TEXT);
  let fresh = true;
  for (let node = walk.nextNode() as Text | null; node; node = walk.nextNode() as Text | null) {
    for (let at = 0; at < node.data.length; at++) {
      if (node.data[at] === '\n') fresh = true;
      else if (fresh && node.data[at]!.trim()) {
        heads.push([node, at]);
        fresh = false;
      }
    }
  }
  return heads;
}

/** 一共几行，每一行从字的上沿往下多远；最后一行再往后一个，是字的下沿 */
function rowsOf(text: HTMLElement) {
  const heads = headsIn(text), base = text.getBoundingClientRect().top, range = document.createRange();
  const top = (index: number) => {
    const head = heads[index];
    if (!head) return text.offsetHeight;
    range.setStart(head[0], head[1]);
    range.setEnd(head[0], head[1] + 1);
    return range.getBoundingClientRect().top - base;
  };
  return { count: heads.length, top };
}

/** 从上沿往下 y 那儿是哪一行 */
export function lineAt(text: HTMLElement, y: number): LineAt {
  const { count, top } = rowsOf(text);
  let low = 0, high = count - 1;
  while (low < high) {
    const middle = Math.ceil((low + high) / 2);
    if (top(middle) <= y) low = middle;
    else high = middle - 1;
  }
  const from = top(low), to = top(low + 1);
  return { line: low, part: to > from ? Math.min(1, Math.max(0, (y - from) / (to - from))) : 0, count };
}

/** 另一份字里的同一处，从它的上沿往下多远 */
export function placeOf(text: HTMLElement, { line, part, count }: LineAt): number {
  const own = rowsOf(text), at = own.count === count ? line : Math.min(own.count - 1, Math.round((line / count) * own.count)), from = own.top(at);
  return from + (own.top(at + 1) - from) * part;
}
