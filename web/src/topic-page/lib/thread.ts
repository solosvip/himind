// 点着的那一句牵到右边依据的那根线，从哪儿起：这句话头一行写到的最右边，连它后面的记号一起算。
// 同一行后面还写着别的话，就从这一栏的右边起，线不从字上划过去。

/** 线头离字空多少 */
const CLEAR = 6;

/** 线头在窗口里的位置；这句话不在页上就没有 */
export function threadStart(art: Element, claim: string): { x: number; y: number } | null {
  const pieces = [...art.querySelectorAll(`[data-claim~="${claim}"]`)];
  const first = pieces[0]?.getClientRects()[0];
  if (!first) return null;
  const y = first.top + first.height / 2;
  const onLine = (rects: Iterable<DOMRect>) => [...rects].filter((rect) => rect.width > 0 && rect.top < y && rect.bottom > y).map((rect) => rect.right);
  // 最后一个字和记号绑在一起（tp-nb），记号也算这句话的
  const own = pieces.flatMap((piece) => [piece, ...(piece.closest('.tp-nb')?.querySelectorAll('.tp-mkb') ?? [])]);
  const end = Math.max(first.right, ...own.flatMap((one) => onLine(one.getClientRects())));
  const line = document.createRange();
  line.selectNodeContents(pieces[0]!.closest('p, li, button')!);
  // 记号右边自带一点空，不算还有字
  const goesOn = onLine(line.getClientRects()).some((right) => right > end + CLEAR + 1);
  return { x: (goesOn ? art.getBoundingClientRect().right : end) + CLEAR, y };
}
