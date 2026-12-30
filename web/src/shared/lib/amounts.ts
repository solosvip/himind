// 一个数和它的单位、一段范围：「2 GB」「188 个」「5 分钟」「第 3 步」「6～7」「21–25 GB」。
// 折行时不拆开：数字单独落在行尾、单位跑到下一行，得回头看。大标题的切法（wordChunks）和知识库的正文都照这一份认。

/** 数字后面的量词、单位开头的那个字 */
export const MEASURES = '个位条只张件本篇部台辆把支根颗粒块片份组套双对家所间次回遍步种类样项点段节章页行句字词天周月年岁号日时分秒刻钟元角毛米厘毫公千百万亿里克斤两吨升度倍成折层楼'
  + '处题道名人版场轮笔门课招胜负平帧期集封杯勺瓶袋盒滴款档栏格列排代票赞';

const UNIT = `(?:[A-Za-z%°]{1,6}(?![\\w-])|分钟|小时|个月|版本|[美欧]元|[毫厘千][升米克瓦]|公[斤里]|[平立]方米|毫秒|英寸|[${MEASURES}])`;
const NUMBER = '\\d[\\d.,]*[A-Za-z%]*';
// 夹在型号、文件名里的数（Q4-35B）不算
const SPAN = `(?<![\\w.-])(?:第\\s?)?${NUMBER}(?:\\s?[–—~～]\\s?${NUMBER})?`;
const AMOUNT = new RegExp(`${SPAN}(?:\\s${UNIT})?`, 'g');
export const ENDS_IN_AMOUNT = new RegExp(`${SPAN}\\s${UNIT}$`);

/** 一截字切成几块，whole 的不许从中间折行 */
export function amounts(text: string): { text: string; whole: boolean }[] {
  const out: { text: string; whole: boolean }[] = [];
  let at = 0;
  for (const hit of text.matchAll(AMOUNT)) {
    // 中间没有空格、没有「～」的本来就拆不开
    if (!/[\s–—~～]/.test(hit[0])) continue;
    if (hit.index > at) out.push({ text: text.slice(at, hit.index), whole: false });
    out.push({ text: hit[0], whole: true });
    at = hit.index + hit[0].length;
  }
  if (at < text.length) out.push({ text: text.slice(at), whole: false });
  return out;
}
