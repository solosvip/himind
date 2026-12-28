// 点着的那一处牵到右边依据的那根线，从哪儿起：这句话头一行写到的最右边，连它后面的叶子一起算。
// 同一行后面还写着别的话，就从这一栏的右边起，线不从字上划过去。
import type { Chosen } from './plan';

/** 线头离字空多少 */
const CLEAR = 6;
/** 表里点着的那一行，底色比字宽出这么多（topicBlocks.css 的 --sp-8） */
const ROW = 8;

/** 点着的那一处在页上是哪几块字。不知道是哪一处的、原来那一处没了的，先认正文里头一处：「要点」只是几个数 */
export function piecesOf(art: Element, { claim, spot }: Chosen): HTMLElement[] {
  const all = [...art.querySelectorAll<HTMLElement>(`[data-claim~="${claim}"]`)];
  const at = all.find((one) => one.dataset.spot === spot) ?? all.find((one) => !one.closest('[data-use="points"]')) ?? all[0];
  return all.filter((one) => one.dataset.spot === at?.dataset.spot);
}

/** 这一行里写着字的几块。格子、名字的框会撑满一整栏，不能拿框量 */
function wordsIn(row: Element): DOMRect[] {
  const walk = document.createTreeWalker(row, NodeFilter.SHOW_TEXT), one = document.createRange(), rects: DOMRect[] = [];
  while (walk.nextNode()) {
    one.selectNode(walk.currentNode);
    rects.push(...one.getClientRects());
  }
  return rects;
}

/** 线头在窗口里的位置；这句话不在页上就没有 */
export function threadStart(art: Element, chosen: Chosen): { x: number; y: number } | null {
  const pieces = piecesOf(art, chosen);
  const first = pieces[0]?.getClientRects()[0];
  if (!first) return null;
  const y = first.top + first.height / 2;
  const onLine = (rects: Iterable<DOMRect>) => [...rects].filter((rect) => rect.width > 0 && rect.top < y && rect.bottom > y).map((rect) => rect.right);
  // 叶子也算这句话的
  const own = [...pieces, ...art.querySelectorAll(`.tp-mkb[data-spot="${pieces[0]!.dataset.spot}"]`)];
  const end = Math.max(first.right, ...own.flatMap((one) => onLine(one.getClientRects())));
  // 表的一行、几格、争议的题目那一行各是一整行（data-row）；表里点着的那一行整行垫着底色
  const row = pieces[0]!.closest('[data-row], p, li')!, whole = row.matches('.tp-tr:not(.tp-th)');
  // 叶子右边自带一点空，不算还有字
  const goesOn = whole || onLine(wordsIn(row)).some((right) => right > end + CLEAR + 1);
  return { x: (goesOn ? art.getBoundingClientRect().right + (whole ? ROW : 0) : end) + CLEAR, y };
}
