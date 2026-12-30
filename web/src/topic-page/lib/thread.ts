// 点着的那一处牵到右边的那根线，从哪儿起、怎么拐：这句话头一行写到的最右边起，连它后面的叶子一起算。
// 同一行后面还写着别的话，就从这一栏的右边起，线不从字上划过去。看原文的那一页也照这里牵。
import { BRIEF_SECTIONS, type Chosen } from './plan';

/** 线头离字空多少 */
const CLEAR = 6;
/** 后面只剩一个标点、一个字的，从它后面起 */
const LAST = 20;
/** 表里点着的那一行，底色比字宽出这么多（topicBlocks.css 的 --sp-8） */
const ROW = 8;

/** 点着的那一处在页上是哪几块字。不知道是哪一处的、原来那一处没了的，先认正文里头一处：开头那几条是从正文里挑出来的 */
export function piecesOf(art: Element, { claim, spot }: Chosen): HTMLElement[] {
  const all = [...art.querySelectorAll<HTMLElement>(`[data-claim~="${claim}"]`)];
  const at = all.find((one) => one.dataset.spot === spot) ?? all.find((one) => !one.closest(BRIEF_SECTIONS)) ?? all[0];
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

interface Line {
  /** 这句话的几块字，后面的叶子也算 */
  own: readonly Element[];
  /** 它在的那一整行 */
  row: Element;
  /** 整行都算它的（表里的一行）：总从这一栏的右边起；底色比字宽出多少 */
  whole?: number;
}

/** 线头在窗口里的位置，照头一块字的头一行 */
export function lineStart(art: Element, { own, row, whole }: Line): { x: number; y: number } {
  const first = own[0]!.getClientRects()[0]!, y = first.top + first.height / 2;
  const onLine = (rects: Iterable<DOMRect>) => [...rects].filter((rect) => rect.width > 0 && rect.top < y && rect.bottom > y).map((rect) => rect.right);
  const end = Math.max(first.right, ...own.flatMap((one) => onLine(one.getClientRects())));
  const far = Math.max(end, ...onLine(wordsIn(row)));
  if (whole !== undefined || far > end + LAST) return { x: art.getBoundingClientRect().right + (whole ?? 0) + CLEAR, y };
  // 叶子右边自带一点空，字紧跟着的不用再往后挪
  return { x: (far > end + CLEAR + 1 ? far : end) + CLEAR, y };
}

/** 点着的那一处的线头；这句话不在页上就没有 */
export function threadStart(art: Element, chosen: Chosen): { x: number; y: number } | null {
  const pieces = piecesOf(art, chosen);
  if (!pieces[0]?.getClientRects().length) return null;
  const leaves = art.querySelectorAll(`.tp-mkb[data-spot="${pieces[0].dataset.spot}"]`);
  // 表的一行、几格、争议的题目那一行各是一整行（data-row）；表里点着的那一行整行垫着底色
  const row = pieces[0].closest('[data-row], p, li')!;
  return lineStart(art, { own: [...pieces, ...leaves], row, ...(row.matches('.tp-tr:not(.tp-th)') ? { whole: ROW } : {}) });
}

/** 从 from 牵到右边 to 那么高的一根线；right 是正文这一栏的右边，过了它才拐弯 */
export function wire(from: { x: number; y: number }, right: number, to: { x: number; y: number }): string {
  if (Math.abs(to.y - from.y) < 2) return `M${from.x} ${from.y}L${to.x} ${from.y}`;
  const bend = Math.max(from.x + 10, right + 14), half = to.x - bend;
  return `M${from.x} ${from.y}L${bend} ${from.y}C${bend + half * 0.55} ${from.y} ${bend + half * 0.45} ${to.y} ${to.x} ${to.y}`;
}
