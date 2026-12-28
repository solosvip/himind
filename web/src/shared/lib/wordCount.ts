// 一段字有多少字：汉字一个算一个；别的文字连着的一串算一个词，中间的撇号、连字符、小数点不拆开（don't、high-res、3.5mm 都是一个）。
// 标点、空格、单独的符号不算。「约几分钟读完」、提示词的字数都照它数。
const HAN = /\p{Script=Han}/gu;
const WORD = /[\p{L}\p{N}]+(?:['’._-][\p{L}\p{N}]+)*/gu;

export function wordCount(text: string): { han: number; words: number } {
  const han = text.match(HAN)?.length ?? 0;
  return { han, words: text.replace(HAN, ' ').match(WORD)?.length ?? 0 };
}
