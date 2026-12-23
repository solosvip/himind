// 详情里的正文怎么排（界面整理第 03 张，规格「字只有两种大小」「一条竖线」）：别人怎么换行、空行、用什么记号，排出来都整齐；字一个不改，只管怎么摆。
// 空行（几个都一样）只当另起一段；「1.」「-」「•」「✅」开头的行，换行后和字对齐，不缩回到记号下面。

export interface ProseLine {
  /** 开头的记号，连它后面的空格；没有是空的 */
  mark: string;
  /** 记号有多宽，决定字从哪开始：dot 一个点或横杠，num 一位数，wide 两位数或表情 */
  kind: 'dot' | 'num' | 'wide' | null;
  text: string;
  /** 缩进去的一层（原文里前面空着两格以上，或者一个制表符） */
  deep: boolean;
}

const EMOJI = String.raw`\p{Extended_Pictographic}(?:\uFE0F|\u200D\p{Extended_Pictographic}|[\u{1F3FB}-\u{1F3FF}])*`;
/** 数字后面跟着的不是数字（「3.5 倍」不是第 3 条）；横杠、点后面要空一格或紧跟着字（「-5」「->」不算）；一行只有一个表情不算记号 */
const MARK = new RegExp(String.raw`^(?:(\d{1,2}[.、)）](?!\d)|[①-⑳]|\d\uFE0F?\u20E3)|([-–—*](?=\s)|[•·●○▪◦➜▶►→](?![-–—>]))|(${EMOJI}))[ \t\u3000]*(?=\S)`, 'u');

export function proseLine(line: string): ProseLine {
  const text = line.trimStart();
  const lead = line.slice(0, line.length - text.length);
  const deep = lead.includes('\t') || lead.length >= 2;
  const found = MARK.exec(text);
  if (!found) return { mark: '', kind: null, text, deep: false };
  const [mark, num, dot] = found;
  const kind = dot ? 'dot' : num && /^\d(?!\d)[.、)）]/.test(num) ? 'num' : 'wide';
  return { mark, kind, text: text.slice(mark.length), deep };
}

/** 一段一段、一行一行 */
export function prose(text: string): ProseLine[][] {
  return text
    .split(/\n[^\S\n]*(?:\n[^\S\n]*)+/)
    .filter((one) => one.trim() !== '')
    .map((one) => one.split('\n').filter((line) => line.trim() !== '').map(proseLine));
}
