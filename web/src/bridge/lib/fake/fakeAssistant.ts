// 假外框里和助手说话那几条路（助手第 05 张，照后台 app/Sources/Agent/Assistant/ 的样子回）：说过的记在内存里，刷新复原。
// 答什么照说的话里有没有这几个字：「是哪条」指着一条、带一句原话；「哪几条」指着两条收藏和知识库里的一样；「写成报告」写一份、看着报告说「再细一点」改选中的那一段（fakeReports.ts）；
// 「上网查」指着网上的两页，「写一段」给一段够长的稿子；
// 「归一下」归一遍类、「标星」「放进」点名改几条、带着标注的照着改那几处（fakeEdits.ts），开着主题、提示词说「这里写的不对」这类的改它（fakeKnowledgeEdits.ts）；
// 「清空」「米灰」「打开备份设置」这类替他点（fakeDeeds.ts）；别的只回一句话。一起整理成知识库的一页走另外两条路（fakeKeep.ts）。
// 一步步走：在想 → 在找 → 在读 → 写一半 → 答完（pace 的「assistant」管一步）。没给「助手」选模型照后台回 428。
// 检查经 window.__fakeShell.assistant 摆布：talk 是现在这段，past 是收起来的；outcome 写了就照它收尾（没答成、换一段答话）。
import {
  ASSISTANT_DEED_PATH, ASSISTANT_FORM_PATH, ASSISTANT_KEEP_PATH, ASSISTANT_LINE_PATH, ASSISTANT_NEW_PATH, ASSISTANT_PAST_PATH, ASSISTANT_PATH,
  ASSISTANT_PATHS, ASSISTANT_REOPEN_PATH,
  ASSISTANT_SAY_PATH, ASSISTANT_STOP_PATH, ASSISTANT_UNDO_PATH, type AssistantNote, type AssistantPlace,
} from '../assistantProtocol';
import type { DeedChoice } from '../assistantDeeds';
import type { FormChosen, FormPicks } from '../assistantForm';
import type { WireItem } from '../protocol';
import { fakeDeeds, type FakeDeedsAround, type WireDeed } from './fakeDeeds';
import { topicNamed } from './fakeKnowledgeNames';
import { fakeEdits, type FakeEditsAround } from './fakeEdits';
import { fakeKeep, type FakeKeepAround, type WireForm } from './fakeKeep';
import { fakeReports, type FakeReportsAround } from './fakeReports';
import { later } from './pace';

interface WireRef {
  key: string;
  kind: 'item' | 'topic' | 'entry' | 'prompt' | 'report' | 'web';
  title: string;
  id?: number;
  author?: string;
  source?: string;
  url?: string;
}

interface WireLine {
  id: number;
  said: string;
  asked_at: string;
  state: 'running' | 'done' | 'stopped' | 'failed';
  answer: string;
  problem?: string;
  quote?: string;
  notes?: AssistantNote[];
  doing?: {
    kind: 'think' | 'search' | 'web' | 'read' | 'tree' | 'write' | 'check' | 'revise' | 'change' | 'sort' | 'act' | 'alike' | 'weigh' | 'page' | 'proof';
    what?: string;
    report?: number;
    edit?: number;
    seen?: number;
    total?: number;
  };
  refs: WireRef[];
  undo?: 'can' | 'done';
  deeds?: WireDeed[];
  form?: WireForm;
  replies?: string[];
  chosen?: FormChosen[];
  keep?: { items: readonly number[]; topic?: string };
}

export interface FakeAssistantControls {
  talk: WireLine[];
  /** 收起来的几段：编号、里面的几句 */
  past: { id: number; lines: WireLine[] }[];
  /** 下一句照它收尾；null 是照说的话答 */
  outcome: Pick<WireLine, 'answer'> & Partial<Pick<WireLine, 'state' | 'problem' | 'refs' | 'deeds'>> | null;
  /** 每句是在哪儿说的，照先后 */
  places: AssistantPlace[];
  /** 每回要整理的是哪几条、补进哪一页 */
  kept: { items: readonly number[]; topic?: string }[];
}

export type FakeAssistantAround = Omit<FakeReportsAround, 'prompts'> & Omit<FakeEditsAround, 'daily'> & FakeDeedsAround & FakeKeepAround;

const CLIP = 24;
/** 写出来的一段稿子：够长，下面有「复制」 */
const DRAFT = [
  '## 纸船下水', '周末折了三只纸船，一只比一只大。头一只刚下水就歪了，**船底没有压平**；第二只漂到了对岸，被一只鸭子当成了伴。', '',
  '- 纸要厚一点', '- 船底压两遍',
].join('\n');

export function fakeAssistant(around: FakeAssistantAround) {
  const { items, moved } = around, reports = fakeReports({ ...around, prompts: () => around.prompted().list });
  const edits = fakeEdits({ ...around, daily: () => around.settings().automatic.check }), deeds = fakeDeeds(around), keep = fakeKeep(around);
  let nextLine = 1, nextTalk = 1;
  const controls: FakeAssistantControls = { talk: [], past: [], outcome: null, places: [], kept: [] };
  const no = (status: number, error: string) => ({ status, body: { error } });
  const yes = (body: unknown) => ({ status: 200, body });
  /** 哪一句改过哪份报告 */
  const revised = new Map<number, number>();
  /** 哪一句改了哪一批 */
  const edited = new Map<number, number>();
  /** 哪一句照标注改了哪一批，那几处改以前什么样；撤过的 over */
  const noted = new Map<number, ReturnType<typeof edits.redo> & { over?: boolean }>();
  const shown = (line: WireLine): object => {
    const redo = noted.get(line.id);
    if (redo) return { ...line, edit: { ...edits.summaryOf(redo.id), done: redo.was.length, undone: 0, unsure: 0 }, undo: redo.over ? 'done' : 'can' };
    const edit = edits.summaryOf(edited.get(line.id) ?? 0);
    if (edit) return { ...line, edit, ...(line.state !== 'running' && edit.done + edit.undone > 0 && { undo: edit.done ? 'can' : 'done' }) };
    const undo = keep.undoOf(line.id) ?? (revised.has(line.id) ? reports.undoOf(revised.get(line.id)!, line.id) : undefined);
    return { ...line, ...(undo && { undo }) };
  };
  const talk = () => yes({ lines: controls.talk.map(shown) });
  const running = () => controls.talk.find((one) => one.state === 'running');

  const refOf = (item: WireItem): WireRef => ({
    key: `${item.source}/${item.source_id ?? item.id}`, kind: 'item', title: item.lead.replace(/\s+/g, ' ').slice(0, CLIP), id: item.id,
    ...(item.author_name && { author: item.author_name }), source: item.source,
  });
  const quoteOf = (item: WireItem) => item.lead.split(/[\n。！？]/)[0]!.trim().slice(0, CLIP);

  /** 上网查到的两页：一页有原话，一页只提到 */
  const WEB: WireRef[] = [
    { key: 'w1', kind: 'web', title: '纸船下水试验记录', author: 'paperboat.example', url: 'https://paperboat.example/water?id=1' },
    { key: 'w2', kind: 'web', title: '哪种纸泡了水不散', author: 'zhi.example', url: 'https://zhi.example/a' },
  ];
  const FOUND = '收藏里没有讲到，下面是网上查到的：\n\n- 牛皮纸折的漂得最久[[w1|牛皮纸折的漂了四十分钟]]\n- 打过蜡的泡了水也不散[[w2]]\n\n两页说的都是静水，流水里没有查到。';

  function reply(said: string): Pick<WireLine, 'answer' | 'refs'> {
    if (said.includes('上网查')) return { answer: FOUND, refs: WEB };
    if (said.includes('写一段')) return { answer: DRAFT, refs: [] };
    const from = items().filter((one) => one.source === 'x' && !one.trashed && one.lead), one = from[6] ?? from[0], other = from[8] ?? from[0];
    if (!one || !other) return { answer: '收藏里还没有内容。', refs: [] };
    if (said.includes('是哪条')) {
      return { answer: `是${one.author_name ?? '编的作者'}发的这条，里面写着同样的话[[${refOf(one).key}|${quoteOf(one)}]]。`, refs: [refOf(one)] };
    }
    if (said.includes('哪几条')) {
      const { id: key, name: title } = topicNamed('手冲发酸怎么调'), topic: WireRef = { key, kind: 'topic', title };
      const cites = [`- 先看这条[[${refOf(one).key}|${quoteOf(one)}]]`, `- 再看这条，说法相反[[${refOf(other).key}|${quoteOf(other)}]]`];
      return { answer: `一共两条，说的不一样：\n\n${cites.join('\n')}\n\n知识库里也归在一处[[${topic.key}]]。`, refs: [refOf(one), refOf(other), topic] };
    }
    return { answer: '收藏里没有讲过这个。', refs: [] };
  }

  /** 正在写的那份怎么停：和后台一样，点了马上停，不等写完手上那一块 */
  let stopWriting: (() => void) | null = null;

  /** 写一份报告：在写 → 一步写出一块 → 核对 → 写好 */
  function write(line: WireLine) {
    const { id, title, blocks, check, done, stop, answer } = reports.begin(line.said), doing = { what: title, report: id };
    stopWriting = stop;
    const steps: (() => void)[] = [
      () => { line.doing = { kind: 'write', ...doing }; },
      ...blocks,
      () => { check(); line.doing = { kind: 'check', ...doing }; },
      () => {
        stopWriting = null;
        done();
        Object.assign(line, { state: 'done', doing: undefined, answer, refs: [{ key: `r${id}`, kind: 'report', title, id }] });
      },
    ];
    const step = () =>
      later('assistant', () => {
        if (line.state !== 'running') return;
        steps.shift()!();
        if (steps.length) step();
        else moved();
      });
    step();
  }

  /** 改报告的一段：在想 → 在改 → 改好 */
  function revise(line: WireLine, id: number, place: AssistantPlace) {
    const { title, begin, done, stop } = reports.revise(line.id, id, place);
    stopWriting = stop;
    later('assistant', () => {
      if (line.state !== 'running') return;
      line.doing = { kind: 'revise', what: title, report: id };
      begin();
      moved();
      later('assistant', () => {
        if (line.state !== 'running') return;
        stopWriting = null;
        done();
        revised.set(line.id, id);
        Object.assign(line, { state: 'done', doing: undefined, answer: `改好了这一段。[[r${id}]]`, refs: [{ key: `r${id}`, kind: 'report', title, id }] });
        moved();
      });
    });
  }

  /** 归一遍类：一步看几条 → 建新分类 → 归好 */
  function sort(line: WireLine) {
    const { id, title, total, steps, settle, end } = edits.begin(line.said);
    stopWriting = () => end('stopped');
    edited.set(line.id, id);
    const now = () => ({ kind: 'sort' as const, what: title, edit: id, seen: edits.controls.list.find((one) => one.id === id)!.seen, total });
    line.doing = now();
    const step = () =>
      later('assistant', () => {
        if (line.state !== 'running') return;
        const next = steps.shift();
        if (next) {
          next();
          line.doing = now();
          step();
        } else {
          stopWriting = null;
          settle();
          end('done');
          const { done, unsure } = edits.summaryOf(id)!;
          Object.assign(line, { state: 'done', doing: undefined, answer: `没分类的 ${total} 条，放好了 ${done - 1} 条；${unsure} 条拿不准，没有动。` });
        }
        moved();
      });
    step();
  }

  /** 点名改几条、改知识库的几处：在改 → 改好 */
  function change(line: WireLine, make = () => edits.change(line.said)) {
    line.doing = { kind: 'change' };
    later('assistant', () => {
      if (line.state !== 'running') return;
      const id = make();
      edited.set(line.id, id);
      const { done } = edits.summaryOf(id)!;
      Object.assign(line, { state: 'done', doing: undefined, answer: edits.quotes(id) ? '已照原文改好。' : `改好了，一共 ${done} 条。` });
      moved();
    });
  }

  /** 照标注改：在改 → 改好。一处都看不懂的只回一句话 */
  function redo(line: WireLine) {
    line.doing = { kind: 'change' };
    later('assistant', () => {
      if (line.state !== 'running') return;
      const done = edits.redo(line.notes!), { said, was } = done, list = said.map((one, at) => `${at + 1}. ${one}`).join('\n');
      if (was.length) noted.set(line.id, done);
      const answer = !said.length ? '没有看懂这几处要改成什么样，都没有动。' : said.length === 1 ? `已照标注改好。${said[0]}。` : `已照标注改好 ${said.length} 处：\n${list}`;
      Object.assign(line, { state: 'done', doing: undefined, answer });
      moved();
    });
  }

  /** 替他点：在处理 → 做好了、备好了、去了 → 答完 */
  function act(line: WireLine, plan: NonNullable<ReturnType<typeof deeds.make>>) {
    line.doing = { kind: 'act', what: plan.what };
    later('assistant', () => {
      if (line.state !== 'running') return;
      Object.assign(line, { doing: { kind: 'think' }, deeds: plan.deeds() });
      later('assistant', () => {
        if (line.state !== 'running') return;
        Object.assign(line, { state: 'done', doing: undefined, answer: plan.answer });
        moved();
      });
    });
  }

  /** 一步步往下走；停下了、换了一段就不走了 */
  function run(line: WireLine, place: AssistantPlace) {
    // 没开着报告说的，是这段聊天里写过、改过的那一份
    const report = place.report ?? controls.talk.flatMap((one) => one.refs ?? []).findLast((one) => one.kind === 'report')?.id;
    const said = controls.outcome || line.notes ? null : keep.reply(line.id, line.said);
    if (said) return walk(line, said.steps, said.finish);
    if (!controls.outcome && line.notes) return redo(line);
    if (!controls.outcome && report && line.said.includes('再细一点')) return revise(line, report, place);
    if (!controls.outcome && line.said.includes('写成报告')) return write(line);
    if (!controls.outcome && line.said.includes('归一下')) return sort(line);
    if (!controls.outcome && edits.asks(line.said, place)) return change(line, () => edits.edit(line.said, place));
    if (!controls.outcome && /标星|放进/.test(line.said)) return change(line);
    const plan = controls.outcome ? null : deeds.make(line.said, place);
    if (plan) return act(line, plan);
    const { answer, refs, state = 'done', problem, deeds: done } = { refs: [], ...(controls.outcome ?? reply(line.said)) } as WireLine;
    controls.outcome = null;
    const half = answer.slice(0, Math.floor(answer.length / 2)).replace(/\[\[[^\]]*$/, '');
    const steps: Partial<WireLine>[] = [
      { doing: { kind: refs[0]?.kind === 'web' ? 'web' : 'search', what: line.said.slice(0, 80) } },
      ...(refs[0] ? [{ doing: { kind: 'read', what: refs[0].title } } as Partial<WireLine>] : []),
      ...(half ? [{ doing: undefined, answer: half }] : []),
      { doing: undefined, answer, refs, state, ...(problem && { problem }), ...(done && { deeds: done }) },
    ];
    const step = () =>
      later('assistant', () => {
        if (line.state !== 'running') return;
        Object.assign(line, steps.shift());
        if (steps.length) step();
        else moved();
      });
    step();
  }

  /** 一步步来，走完了收尾；停下了、换了一段就不走了 */
  function walk(line: WireLine, steps: readonly WireLine['doing'][], end: () => Partial<WireLine>) {
    const [first, ...rest] = steps;
    line.doing = first;
    later('assistant', () => {
      if (line.state !== 'running') return;
      if (rest.length) return walk(line, rest, end);
      Object.assign(line, { state: 'done', doing: undefined, ...end() });
      moved();
    });
  }
  const begin = (said: string, more: Partial<WireLine> = {}): WireLine => {
    const line: WireLine = {
      id: nextLine++, said, asked_at: new Date().toISOString(), state: 'running', answer: '', doing: { kind: 'think' }, refs: [], ...more,
    };
    controls.talk.forEach((one) => delete one.form);
    controls.talk.push(line);
    return line;
  };

  const halt = () => {
    const line = running();
    if (line) Object.assign(line, { state: 'stopped', doing: undefined });
    stopWriting?.();
    stopWriting = null;
  };
  const close = () => {
    halt();
    if (controls.talk.length) controls.past.unshift({ id: nextTalk++, lines: controls.talk });
    controls.talk = [];
  };

  async function answer(method: string, path: string, raw: string | undefined, params = new URLSearchParams()) {
    const body = JSON.parse(raw ?? '{}') as {
      text?: string; place?: AssistantPlace; id?: number; choice?: DeedChoice; notes?: { row: number; text: string }[];
      items?: number[]; topic?: string; picks?: FormPicks; touched?: string[];
    };
    if (method === 'GET' && path === ASSISTANT_PATH) return talk();
    if (method === 'GET' && path === ASSISTANT_LINE_PATH) {
      const line = controls.talk.find((one) => one.id === Number(params.get('id')));
      return line ? yes(shown(line)) : no(404, '没有这一句');
    }
    if (method === 'GET' && path === ASSISTANT_PAST_PATH) {
      return yes({ talks: controls.past.map(({ id, lines }) => ({ id, said: lines[0]!.said || lines[0]!.notes![0]!.text, at: lines.at(-1)!.asked_at })) });
    }
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    if (path === ASSISTANT_SAY_PATH) {
      const notes = body.notes?.map((one) => ({ ...one, title: edits.nameOf(one.row) ?? '' }));
      if (!body.text?.trim() && !notes?.length) return no(400, 'text 不能是空的');
      if (running()) return no(409, '上一句还没有答完');
      if (!around.uses().assistant) return no(428, '未选择模型，请在设置的「AI 功能」中为「助手」选择');
      const place = body.place ?? {}, asked_at = new Date().toISOString();
      const line: WireLine = { id: nextLine++, said: body.text?.trim() ?? '', asked_at, state: 'running', answer: '', doing: { kind: 'think' }, refs: [] };
      if (place.quote) line.quote = place.quote;
      if (notes?.length) line.notes = notes;
      controls.places.push(place);
      controls.talk.push(line);
      const first = { ...line };
      run(line, place);
      return yes(first);
    }
    if (path === ASSISTANT_KEEP_PATH || path === ASSISTANT_FORM_PATH) {
      if (running()) return no(409, '上一句还没有答完');
      if (!around.uses().assistant) return no(428, '未选择模型，请在设置的「AI 功能」中为「助手」选择');
    }
    if (path === ASSISTANT_KEEP_PATH) {
      const made = keep.begin(body.items ?? [], body.topic);
      if (!made) return no(404, '找不到这条收藏');
      const to = { items: body.items!, ...(body.topic && { topic: body.topic }) };
      controls.kept.push(to);
      const line = begin(body.topic ? '补进知识库的这一页' : '存到知识库', { quote: made.title });
      walk(line, [{ kind: 'read', what: made.title }, ...made.steps], () => {
        // 没想成的带着是哪几条，重试照它
        const failed = controls.outcome && { ...controls.outcome, keep: to };
        controls.outcome = null;
        return failed ?? { answer: made.answer, ...made.said };
      });
      return yes({ ...line });
    }
    if (path === ASSISTANT_FORM_PATH) {
      const done = keep.fill(nextLine, body.id ?? 0, body.picks ?? {}, body.touched ?? [], body.text?.trim() ?? '');
      if (!done) return no(409, '这一屏已经交过了');
      const line = begin(body.text?.trim() ?? '', { chosen: done.chosen });
      walk(line, done.pages.length ? [{ kind: 'page', what: done.pages.map((one) => one.title).join('、') }, { kind: 'proof' }] : [{ kind: 'think' }],
          done.finish);
      return yes({ ...line });
    }
    if (path === ASSISTANT_DEED_PATH) {
      const line = controls.talk.find((one) => one.deeds?.some((deed) => deed.id === body.id)), deed = line?.deeds!.find((one) => one.id === body.id);
      const why = deed && body.choice ? deeds.pick(deed, body.choice) : null;
      return !line ? no(404, '没有这一项操作') : why ? no(409, why) : yes(shown(line));
    }
    if (path === ASSISTANT_STOP_PATH) halt();
    if (path === ASSISTANT_NEW_PATH) close();
    if (path === ASSISTANT_UNDO_PATH) {
      if (keep.undoOf(body.id ?? 0)) {
        keep.undo(body.id!);
        return talk();
      }
      const redo = noted.get(body.id ?? 0);
      if (redo) {
        redo.over = true;
        edits.unredo(redo.id, redo.was);
        return talk();
      }
      const report = revised.get(body.id ?? 0), edit = edited.get(body.id ?? 0);
      if (edit) {
        edits.undo(edit);
        return talk();
      }
      if (!report || !reports.undoOf(report, body.id!)) return no(409, '这一处后来又改过，或者报告已被删除，无法撤销');
      if (reports.undoOf(report, body.id!) === 'can') reports.undo(report);
    }
    if (path === ASSISTANT_REOPEN_PATH) {
      const back = controls.past.find((one) => one.id === body.id);
      if (!back) return no(404, '没有这一段聊天');
      controls.past = controls.past.filter((one) => one !== back);
      close();
      controls.talk = back.lines;
    }
    moved();
    return talk();
  }

  return { assistant: { controls, paths: ASSISTANT_PATHS as readonly string[], answer }, reports, edits };
}
