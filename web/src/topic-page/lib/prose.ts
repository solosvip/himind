// 主题页的一行字怎么读：加黑、等宽、网址，和 [^s…] 这种出处记号。记号归它前面那一句话管；
// 记号写在标点前面还是后面，画出来都排在标点后面，记号不落到下一行开头。一段里分几块在 blocks.ts。
import { BARE_URL } from '../../markdown';
import { dateText, dayDate, wordChunks } from '../../shared';
import { marked, markersWithPunctuation } from './marker';

export interface Piece {
  style: 'text' | 'bold' | 'code' | 'link';
  text: string;
  /** 链接指到哪；直接写在句子里的网址，页上不带开头的 https:// */
  url?: string;
}

export interface Say {
  /** 这一句挂着哪几条说法 */
  claims: readonly string[];
  /** 除了最后一个词的那些 */
  body: readonly Piece[];
  /** 最后一个词和后面的标点：和记号绑在一起，不拆行 */
  tail: readonly Piece[];
}

export type Run = Say | { claims: null; body: readonly Piece[]; tail: readonly Piece[] };

/** 一行：一句一句 */
export type Line = readonly Run[];

// 加黑、等宽、MD 链接，和直接写在句子里的网址
const INLINE = new RegExp(`\\*\\*(.+?)\\*\\*|\`([^\`]+)\`|\\[([^\\]^]+)\\]\\((https?:[^)\\s]+)\\)|(${BARE_URL.source})`, 'g');

export function pieces(text: string): Piece[] {
  const out: Piece[] = [];
  let at = 0;
  const plain = (to: number) => {
    if (to > at) out.push({ style: 'text', text: text.slice(at, to) });
  };
  for (const hit of text.matchAll(INLINE)) {
    plain(hit.index);
    if (hit[5] !== undefined) out.push({ style: 'link', text: hit[5].replace(/^https?:\/\/(www\.)?|\/$/g, ''), url: hit[5] });
    else if (hit[1] !== undefined) out.push({ style: 'bold', text: hit[1] });
    else if (hit[2] !== undefined) out.push({ style: 'code', text: hit[2] });
    else out.push({ style: 'link', text: hit[3]!, url: hit[4]! });
    at = hit.index + hit[0].length;
  }
  plain(text.length);
  return out;
}

// 数和它的单位、一段范围：「2 GB」「188 个」「6～7」「21–25 GB」。夹在型号、文件名里的数（Q4-35B）不算
const UNIT = '(?:[A-Za-z%°]{1,6}(?![\\w-])|[个位条只张件本篇部台辆支颗粒块片份组套双家次回遍步种类样项点段节章页行句字词天周月年岁日时分秒元米克斤倍成层万亿千百道款档])';
const NUMBER = '\\d[\\d.,]*[A-Za-z%]*';
const AMOUNT = new RegExp(`(?<![\\w.-])${NUMBER}(?:\\s?[–—~～]\\s?${NUMBER})?(?:\\s${UNIT})?`, 'g');
const ENDS_IN_AMOUNT = new RegExp(`(?<![\\w.-])${NUMBER}(?:\\s?[–—~～]\\s?${NUMBER})?\\s${UNIT}$`);

/** 一截字切成几块，whole 的不许从中间折行：数字单独落在行尾、单位跑到下一行，得回头看 */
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

/** 看末尾这么多字就够切出最后一个词 */
const NEAR = 24;
/** 比这长的词（多半是英文）不整个绑着：一行里剩得少时会空出一大截 */
const LONG_WORD = 10;

/** 末尾那个词几个字：连着标点和记号一起不折行，叶子不落单，词也不从中间断开。末尾是数和单位的，从数字算起 */
export function lastWord(text: string): number {
  const end = text.slice(-NEAR), word = wordChunks(end).at(-1) ?? '';
  return Math.max(word.length <= LONG_WORD ? word.length : 1, ENDS_IN_AMOUNT.exec(end)?.[0].length ?? 0);
}

/** 从末尾摘下一个词，和后面的标点放一起 */
function split(body: Piece[], punctuation: string): { body: Piece[]; tail: Piece[] } {
  const last = body.at(-1);
  const tail: Piece[] = [];
  if (last?.style === 'text') {
    const cut = last.text.length - lastWord(last.text);
    tail.push({ style: 'text', text: last.text.slice(cut) });
    body = cut > 0 ? [...body.slice(0, -1), { style: 'text', text: last.text.slice(0, cut) }] : body.slice(0, -1);
  } else if (last && last.style !== 'link') {
    // 长网址不能整条绑着不换行，只绑后面的标点
    tail.push(last);
    body = body.slice(0, -1);
  }
  if (punctuation) tail.push({ style: 'text', text: punctuation });
  return { body, tail };
}

export function runs(line: string): Run[] {
  const out: Run[] = [];
  let at = 0;
  for (const hit of line.matchAll(markersWithPunctuation())) {
    out.push({ claims: marked(hit[1]!), ...split(pieces(line.slice(at, hit.index)), hit[2]!) });
    at = hit.index + hit[0].length;
  }
  if (at < line.length) out.push({ claims: null, body: pieces(line.slice(at)), tail: [] });
  return out;
}

// 三个反引号之间的、行内代码、网址原样过去，剩下的才认日子
const RAW = `\`{3,}[\\s\\S]*?(?:\`{3,}|$)|\`[^\`\\n]+\`|${BARE_URL.source}`;
const DAYS = new RegExp(`${RAW}|(?<lead> ?)(?<![\\w./-])(?<on>\\d{4}-\\d{2}-\\d{2})(?![\\w/-]|\\.\\w)(?<tail> ?)`, 'g');
const [HAN_BEFORE, HAN_AFTER] = [/\p{Script=Han}$/u, /^\p{Script=Han}/u];

/** AI 写的日子存成 2026-12-05 这样，隔年看才分得清是哪一年；页上照读法写，不是今年的带上年份。
 *  一格里只有它的照全应用的写「12月5日」，夹在话里的和别的数一样空开：「12 月 5 日」 */
export function withDates(text: string, now: Date): string {
  return text.replace(DAYS, (hit, ...rest) => {
    const { on, lead, tail } = rest.at(-1) as Partial<Record<'on' | 'lead' | 'tail', string>>, day = dayDate(on ?? '');
    if (Number.isNaN(day.getTime())) return hit;
    const at = rest.at(-3) as number, before = text.slice(0, at), after = text.slice(at + hit.length), said = dateText(day, now);
    if (/(?:^|[|｜\n])\s*$/.test(before) && /^\s*(?:$|[|｜\n]|\[\^)/.test(after)) return `${lead}${said}${tail}`;
    return (lead || HAN_BEFORE.test(before) ? ' ' : '') + said.replace(/\d+/g, ' $& ').trim() + (tail && !HAN_AFTER.test(after) ? ' ' : '');
  });
}

/** 几行里引到的说法，照出现的先后，不重复 */
export const citedIn = (lines: readonly Line[]): string[] => [...new Set(lines.flatMap((line) => line.flatMap((run) => run.claims ?? [])))];

/** 换行接起来：中文直接接；两边是英文、数字（左边也算英文标点）的补一个空格，不然两个词粘在一起 */
export const join = (lines: readonly string[]) =>
  lines.reduce((all, line) => (/[A-Za-z0-9.,;:!?]$/.test(all) && /^[A-Za-z0-9]/.test(line) ? `${all} ${line}` : all + line), '');
