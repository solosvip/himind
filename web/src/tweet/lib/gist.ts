// 一条推文先露哪句（界面整理第 02 张，DESIGN.md「十、布局」一条露多少）：读成「最要紧的那句、接着的话、指向哪」。
// 只挑、只接，不改字；全文在详情里。别人怎么换行、空行、堆表情，露出来的都是一句话加一小段。

export interface Gist {
  /** 最要紧的那句：原文开头第一句完整的话 */
  lead: string;
  /** 接着的话：空行、换行都接成一段 */
  rest: string;
  /** 文中的网址，不重复：去掉 https://、www. 和末尾的斜杠；太长的由那一行自己收住 */
  links: string[];
}

/** 开头的行短过这么宽撑不起一句话，和下一行接起来（「兄弟们」「重磅！」） */
const SHORT = 7;
/** 一行在这么宽以内整行就是那句，不找句号 */
const WHOLE = 44;
/** 一句最长到这么宽（两行放得下），再长找逗号断开 */
export const LONGEST_LEAD = 60;
/** 在逗号处断开，前面至少留这么宽 */
const ENOUGH = 12;
/** 只看开头这么多字：露出来的最多五行，长文后面的不用读 */
const FAR = 1500;

const LINK = /https?:\/\/[^\s，。；！？、）)】」]+/g;
const MARK = /^(?:[-*•·▪●○◦→▶►✅☑✔❌]\uFE0F?|\d{1,2}[.、)）](?!\d)|\d\uFE0F?\u20E3|[\p{Extended_Pictographic}\uFE0F\u200D]+)\s*/u;
/** 句尾挂着的表情、冒号、逗号：露出来时后面没有东西接，去掉 */
const TAIL = /[\s\p{Extended_Pictographic}\uFE0F\u200D↓:：,，、]+$/u;
const STOP = /[。！？!?；;]+["”’」』）)]*|\.(?=\s+["“]?\p{Lu})/gu;
const COMMA = /[，,：:]|——?|\s[-–—]\s/gu;
const CLOSED = /[。！？!?；;，,：:、.…]["”’」』）)]*$/u;

const bare = (url: string) => url.replace(/^https?:\/\/(www\.)?/, '').replace(/\/$/, '');
const hasWords = (text: string) => /[\p{L}\p{N}]/u.test(text);
const isHan = (char: string | undefined) => char !== undefined && /[\p{Script=Han}\u3000-\u303F\uFF00-\uFFEF]/u.test(char);
/** 数字结尾的「1,000」「3:20」不在中间断 */
const endsInDigit = (text: string) => /\d$/.test(text);

/** 一段字有几个字宽：中日韩的字、全角标点算 1，别的算一半多一点 */
export function textWidth(text: string): number {
  let width = 0;
  for (const char of text) width += char.codePointAt(0)! >= 0x2e80 ? 1 : 0.55;
  return width;
}

/** 两截接成一段：前一截收了尾的直接接（英文隔一格），没收尾的中文空一个字、英文隔一格 */
function join(before: string, after: string): string {
  if (!before) return after;
  const han = isHan(before.at(-1)) || isHan(after[0]);
  if (CLOSED.test(before)) return before + (han ? '' : ' ') + after;
  return before + (han ? '\u3000' : ' ') + after;
}

/** 一行里的第一句，和剩下的 */
function firstSentence(line: string): [string, string] {
  if (textWidth(line) <= WHOLE) return [line, ''];
  for (const found of line.matchAll(STOP)) {
    const end = found.index + found[0].length;
    const width = textWidth(line.slice(0, end));
    if (width < SHORT) continue;
    if (width > LONGEST_LEAD) break;
    return [line.slice(0, end), line.slice(end).trim()];
  }
  if (textWidth(line) <= LONGEST_LEAD) return [line, ''];
  let cut = 0;
  let rest = 0;
  for (const found of line.matchAll(COMMA)) {
    const before = line.slice(0, found.index);
    const width = textWidth(before);
    if (width > LONGEST_LEAD) break;
    if (width < ENOUGH || endsInDigit(before)) continue;
    cut = found.index;
    rest = found.index + found[0].length;
  }
  return cut ? [line.slice(0, cut), line.slice(rest).trim()] : [line, ''];
}

export function gist(text: string): Gist {
  const links = [...new Set((text.match(LINK) ?? []).map(bare))];
  const lines = text
    .replace(LINK, ' ')
    .slice(0, FAR)
    .split('\n')
    .map((line) => line.replace(/\s+/g, ' ').trim())
    .filter(hasWords)
    .map((line) => line.replace(MARK, ''));
  let first = lines.shift() ?? '';
  while (lines.length > 0 && textWidth(first) < SHORT) {
    const short = first.replace(TAIL, '');
    const next = lines.shift()!;
    first = short + (/[！!？?。]$/.test(short) ? (isHan(next[0]) ? '' : ' ') : isHan(short.at(-1)) ? '，' : ' ') + next;
  }
  const [lead, over] = firstSentence(first);
  return { lead: lead.replace(TAIL, '') || lead, rest: [over, ...lines].filter(Boolean).reduce(join, ''), links };
}
