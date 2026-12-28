// 能照着填的一段（提示词、写作方法的模板）里，要换成自己的那几处单独成段，画的时候标出来。
/** 要换成自己的那几处：【】〔〕和英文方括号 */
const BLANK = /【[^】]*】|〔[^〕]*〕|\[[A-Za-z][^\]\n]{1,40}\]/g;

export interface BlankPart {
  text: string;
  blank: boolean;
}

/** 照要换的那几处切开；接起来还是原样 */
export function blanks(text: string): BlankPart[] {
  const out: BlankPart[] = [];
  let from = 0;
  for (const found of text.matchAll(BLANK)) {
    if (found.index > from) out.push({ text: text.slice(from, found.index), blank: false });
    out.push({ text: found[0], blank: true });
    from = found.index + found[0].length;
  }
  if (from < text.length) out.push({ text: text.slice(from), blank: false });
  return out;
}
