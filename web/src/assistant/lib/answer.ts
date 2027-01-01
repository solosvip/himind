// 助手答的一段话怎么排（纯函数）：一段段的话、一行一个的几点；里面指着哪一条的记号 [[编号|原话]] 换成小数字，
// 指着的几样照头一回出现的先后另列在下面，点小数字、点那一样都是去看它。后来删了的（refs 里没有）那个记号不露。
// 标题、粗体写了的也认：加粗，不把星号、井号露给用户看。
import type { AssistantDeed, AssistantLine, AssistantRef, EditSummary } from '../../bridge';
import { bareText, CITE, citedBits, replaceCites, type Bit } from '../../shared';

export type Part = { kind: 'say'; bits: Bit[] } | { kind: 'points'; ordered: boolean; points: Bit[][] };

/** 指着的一样；quote 是头一回指着它时抄的那句 */
export interface Cited {
  ref: AssistantRef;
  quote: string | undefined;
}

export interface Answer {
  parts: Part[];
  cited: Cited[];
  /** 小数字露不露：从头到尾只指着一处的，下面那一样就够了 */
  numbered: boolean;
}

const POINT = /^\s*(?:([-•*])\s+|\d+(?:[.)]\s+|、))/;
/** 稿子里的小标题：井号不露，字加粗 */
const HEAD = /^#{1,6}\s+/;
/** 单独一行的 ```：把一段稿子、代码框起来用的，不给人看 */
const FENCE = /^\s*```[\w-]*\s*$/;
/** 冒号后面直接跟着的一个或几个记号 */
const AFTER_COLON = new RegExp(`([:：][ \\t]*)((?:${CITE}[ \\t]*[、，,和]?[ \\t]*)+)`, 'g');
/** 记号前后都收了句的 */
const TWICE = new RegExp(`([。！？!?][」』”"]?(?:[ \\t]*${CITE})+)[ \\t]*[。；;]`, 'g');
const inner = (words: string) => words.replace(/[「」]/g, (one) => (one === '「' ? '『' : '』'));

/** 去掉记号也读得通：记号里的字用户看不到，模型常当他看得到，写成「他说：[[x/1|别天天浇水]]。」。冒号后面的露出那句原话，没抄原话的露名字 */
function readable({ answer, refs }: Pick<AssistantLine, 'answer' | 'refs'>): string {
  const names = new Map(refs.map((one) => [one.key, one.title]));
  const spoken = (mark: string, key: string, quote: string | undefined) => {
    const words = quote ?? names.get(key);
    return words ? `「${inner(words)}」${mark}` : mark;
  };
  return answer.replace(AFTER_COLON, (_, colon: string, marks: string) => colon + replaceCites(marks, spoken)).replace(TWICE, '$1');
}

export function readAnswer({ answer, refs }: Pick<AssistantLine, 'answer' | 'refs'>): Answer {
  const known = new Map(refs.map((one) => [one.key, one])), cited: Cited[] = [], spots = new Set<string>();
  const numberOf = (key: string, quote: string | undefined) => {
    const ref = known.get(key);
    if (!ref) return null;
    spots.add(`${ref.key}|${quote ?? ''}`);
    let at = cited.findIndex((one) => one.ref.key === ref.key);
    if (at < 0) at = cited.push({ ref, quote }) - 1;
    else cited[at]!.quote ??= quote;
    return at + 1;
  };

  const bitsOf = (line: string) => citedBits(line, numberOf);

  const parts: Part[] = [];
  let open = false;
  for (const line of readable({ answer, refs }).split('\n')) {
    if (!line.trim() || FENCE.test(line)) {
      open = false;
      continue;
    }
    const point = POINT.exec(line), last = parts.at(-1);
    const named = line.trim().replace(HEAD, '');
    if (!point && named !== line.trim()) parts.push({ kind: 'say', bits: bitsOf(named).map((bit) => (bit.kind === 'text' ? { ...bit, strong: true } : bit)) });
    else if (!point) parts.push({ kind: 'say', bits: bitsOf(named) });
    else {
      const ordered = !point[1], bits = bitsOf(line.slice(point[0].length).trim());
      if (open && last?.kind === 'points' && last.ordered === ordered) last.points.push(bits);
      else parts.push({ kind: 'points', ordered, points: [bits] });
    }
    open = true;
  }
  return { parts, cited, numbered: spots.size > 1 };
}

/** 一行写得下的样子：框收着时写它 */
export const plainAnswer = (line: Pick<AssistantLine, 'answer' | 'refs'>) =>
  bareText(readable(line)).split('\n').filter((one) => !FENCE.test(one))
    .map((one) => one.replace(POINT, '').replace(HEAD, '').trim()).filter(Boolean).join(' ');

/** 拷出去的稿子：分段、一行一个的照旧，记号、标题和粗体的星号不带；拿掉记号以后，标点前面空着的一格也拿掉 */
export const copiedAnswer = (line: Pick<AssistantLine, 'answer' | 'refs'>) =>
  bareText(readable(line)).split('\n').filter((one) => !FENCE.test(one))
    .map((one) => one.replace(HEAD, '').replace(/ +(?=[，。；：、！？]|$)/g, '')).join('\n').replace(/\n{3,}/g, '\n\n').trim();

/** 这么长的多半是写好的稿子，下面给一颗「复制」 */
const COPIED = 60;
export const isCopied = ({ state, answer }: Pick<AssistantLine, 'state' | 'answer'>) => state !== 'running' && bareText(answer).trim().length >= COPIED;

/** 改过的一批，当成一样指着的东西；只改了知识库里一处的，去的是那一处 */
export const batchRef = ({ id, title, at }: Pick<EditSummary, 'id' | 'title' | 'at'>): AssistantRef =>
  ({ key: `b${id}`, kind: 'edit', id, title, author: null, source: null, ...(at && { at }) });

/** 正在答的那一句在做哪一步 */
export function doingText({ doing }: Pick<AssistantLine, 'doing'>): string {
  switch (doing?.kind) {
    case 'think': return '正在思考';
    case 'search': return doing.what ? `正在查找「${doing.what}」` : '正在查找';
    case 'web': return doing.what ? `正在上网搜索「${doing.what}」` : '正在上网搜索';
    case 'read': return doing.what ? `正在阅读「${doing.what}」` : '正在阅读原文';
    case 'tree': return '正在查看知识树';
    case 'write': return '正在撰写报告';
    case 'check': return '正在核对报告';
    case 'revise': return '正在修改报告';
    case 'change': return '正在修改';
    case 'act': return doing.what ? `正在处理「${doing.what}」` : '正在处理';
    case 'alike': return '正在全部收藏里查找相关内容';
    case 'weigh': return doing.what ? `正在逐条查看找到的 ${doing.what}` : '正在逐条查看找到的内容';
    case 'page': return doing.what ? `正在撰写「${doing.what}」` : '正在撰写';
    case 'proof': return '正在逐句核对原文';
    case 'sort': return doing.sort ? `正在整理，看了 ${doing.sort.seen} / ${doing.sort.total} 条` : '正在整理';
    default: return '正在回答';
  }
}

/** 改了东西的，框收着时后面还有一颗「撤销」：答的话长过这么多字，只写改好了几处 */
const BRIEF = 14;

type Ending = Pick<AssistantLine, 'state' | 'answer' | 'problem' | 'refs'> & Partial<Pick<AssistantLine, 'undo' | 'edit' | 'notes' | 'deeds' | 'form'>>;

/** 替他点的里只有一样撤得了：框收着时「撤销」管的是它。改过收藏的先管那一批 */
export function soleUndo({ undo, deeds = [] }: Pick<Ending, 'undo' | 'deeds'>): AssistantDeed | null {
  const able = deeds.filter((one) => one.undoable);
  return !undo && able.length === 1 ? able[0]! : null;
}

/** 答完了、停下了、没答成，框收着时那一行写什么 */
export function endText(line: Ending): string {
  if (line.undo === 'done') return '已撤销修改';
  // 等他点的要写出来：答的话里说得再清楚，不展开看不到那颗「执行」
  if (line.form && line.state === 'done') return '相关收藏已找到，等待选择';
  const deeds = (line.deeds ?? []).filter((one) => !one.going), waiting = deeds.filter((one) => one.state === 'waiting').length;
  if (waiting) return `${waiting} 项操作待确认`;
  if (!line.edit && deeds.length && deeds.every((one) => one.state === 'undone')) return '已撤销修改';
  // 做到一半的：改好的还在，撤不撤他自己定
  const half = line.edit?.done ? `，已改好 ${line.edit.done} 处` : '', problem = line.problem ?? '未能回答';
  if (line.state === 'failed') return half ? problem.replace(/。$/, '') + half : problem;
  if (line.state === 'stopped') return `已停止${half}`;
  const said = plainAnswer(line);
  // 新建的那一类空了跟着撤，也算改了一处
  if (line.edit?.done && line.notes) return `照标注改好了 ${Math.min(line.notes.length, line.edit.done)} 处`;
  if (line.edit?.done && said.length > BRIEF) return `改好了 ${line.edit.done} 处`;
  return (said.length > BRIEF && soleUndo(line)?.title) || said;
}
