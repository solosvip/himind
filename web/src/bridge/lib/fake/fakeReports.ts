// 假外框里助手写的报告（助手第 06 张，照后台 app/Sources/Agent/Assistant/ReportRoutes.swift 的样子回）：记在内存里，刷新复原。
// 平常有编好的三份：写全的、只凭知识库的、写到一半停下的（reportSamples.ts），网址带 ?reports=50 的再往前编够这么多；什么都没收过时一份都没有。
// 在聊天里说「写成报告」就再写一份（fakeAssistant.ts 叫 begin），一步写出一块，最后核对；说「再细一点」改选中的那一段（revise）。检查经 window.__fakeShell.reports 摆布。
import type { AssistantPlace } from '../assistantProtocol';
import {
  REPORT_PATH, REPORT_PATHS, REPORT_PURGE_PATH, REPORT_REMOVE_PATH, REPORT_RENAME_PATH, REPORT_RESTORE_PATH, REPORT_UNDO_PATH, REPORTS_PATH,
} from '../reportProtocol';
import type { WireItem } from '../protocol';
import type { WirePrompt } from './promptSamples';
import { fullReport, itemSource, shortReport, type WireBlock, type WireReport } from './reportSamples';

export interface FakeReportsControls {
  /** 新的在前 */
  list: WireReport[];
  /** 废纸篓里的，刚移进去的在前 */
  trashed: WireReport[];
  /** 换成这样，说变了 */
  change(id: number, next: (was: WireReport) => WireReport): void;
}

export interface FakeReportsAround {
  items(): readonly WireItem[];
  prompts(): readonly WirePrompt[];
  moved(): void;
}

const DAY = 86_400_000;
const CITED = /\[\[([^\]|]+)[^\]]*\]\]/g;
/** 只留字：和后台一样，照它认选中的是哪一段 */
const lettersOf = (text: string) => text.replace(CITED, '').replace(/[^\p{L}]/gu, '');
function wordsIn({ text = '', items = [], head = [], rows = [], figures = [] }: WireBlock) {
  const steps = items.flatMap((one) => [one.text, ...(one.figures ?? []).map((had) => had.text)]);
  return lettersOf([text, ...steps, ...head, ...rows.flat(), ...figures.map((one) => one.text)].join(''));
}
/** 开头那段答，去掉记号 */
const leadOf = ({ blocks }: WireReport) => blocks[0]?.text?.replace(CITED, '').replaceAll('**', '');

/** 写进去了的那几条：和后台一样，停下的也只列用到的 */
function usedIn(blocks: WireReport['blocks'], sources: WireReport['sources']) {
  const text = JSON.stringify(blocks);
  return sources.filter(({ key }) => ['|', ']', '"'].some((end) => text.includes(key + end)));
}

export function fakeReports({ items, prompts, moved }: FakeReportsAround) {
  const query = new URLSearchParams(globalThis.location?.search ?? '');
  let list: WireReport[] | null = null, next = 4;
  /** 改以前的样子，后改的在后面；line 是聊天里哪一句叫它改的 */
  let edits: { id: number; line: number; was: WireReport }[] = [];
  const ago = (days: number) => new Date(Date.now() - days * DAY).toISOString();
  const start = (): WireReport[] => {
    if (query.has('empty')) return [];
    const full = fullReport({ items: items(), prompts: prompts() }), brief = shortReport();
    const older = Array.from({ length: Number(query.get('reports') ?? 3) - 3 }, (_, at): WireReport =>
      ({ id: 1000 + at, ...brief, title: `${brief.title}（${at + 2}）`, state: 'done', began_at: ago(10 + at) }));
    return [
      { id: 3, ...full, state: 'done', began_at: ago(0) },
      { id: 2, ...brief, state: 'done', began_at: ago(2) },
      { id: 1, ...brief, title: '出门几天，盆里的花谁来浇', state: 'stopped', began_at: ago(9), blocks: brief.blocks.slice(0, 1), sources: brief.sources.slice(0, 2) },
      ...older,
    ];
  };
  const controls: FakeReportsControls = {
    get list() {
      return (list ??= start());
    },
    set list(now) {
      list = now;
    },
    trashed: [],
    change(id, change) {
      controls.list = controls.list.map((one) => (one.id === id ? change(one) : one));
      moved();
    },
  };
  const yes = (body: unknown) => ({ status: 200, body }), no = (status: number, error: string) => ({ status, body: { error } });
  const summary = (one: WireReport) =>
    ({ id: one.id, title: one.title, state: one.state, began_at: one.began_at, lead: leadOf(one), used: one.sources.length });
  const summaries = () => yes({ reports: controls.list.map(summary), trashed: controls.trashed.map(summary) });

  const put = (id: number, change: Partial<WireReport>) => void (controls.list = controls.list.map((one) => (one.id === id ? { ...one, ...change } : one)));

  /** 撤掉最近改的一处；没有可撤的回 false */
  function undo(id: number) {
    const last = edits.findLast((one) => one.id === id);
    if (!last) return false;
    edits = edits.filter((one) => one !== last);
    put(id, { edits: 0, ...last.was });
    return true;
  }
  /** 聊天里的这一句改的还撤不撤得了 */
  const undoOf = (id: number, line: number) =>
    edits.some((one) => one.line === line) ? (edits.findLast((one) => one.id === id)?.line === line ? 'can' as const : undefined) : 'done' as const;

  /** 改选中的那一段：选中的字在哪一块（一步步里的只改那一步），先标着，改好了多一句、多一段 */
  function revise(line: number, id: number, { quote = '', passage = '' }: AssistantPlace) {
    const was = controls.list.find((one) => one.id === id)!, near = lettersOf(passage), words = lettersOf(quote);
    const holds = (text: string) => (near ? text.startsWith(near) || near.startsWith(text) : text.includes(words));
    const stepAt = (one: WireBlock) => one.items?.findIndex((item) => holds(lettersOf(item.text))) ?? -1;
    const at = Math.max(was.blocks.findIndex((one) => holds(wordsIn(one)) || stepAt(one) >= 0), 0), old = was.blocks[at]!, step = stepAt(old);
    const more = '每一处都回原文里对过，改的只有这一段。', after: WireBlock = { kind: 'text', text: '原来的几句一个字没动。' };
    const swap = (fresh: WireBlock[]) => [...was.blocks.slice(0, at), ...fresh, ...was.blocks.slice(at + 1)];
    const steps = (change: (text: string) => object) =>
      [{ ...old, items: old.items!.map((one, n) => (n === step ? { ...one, ...change(one.text) } : one)) }];
    return {
      title: was.title,
      begin: () => put(id, { blocks: swap(step < 0 ? [{ ...old, changing: true }] : steps(() => ({ changing: true }))) }),
      done: () => {
        edits = [...edits, { id, line, was }];
        const fresh = step >= 0 ? steps((text) => ({ text: text + more }))
          : old.kind === 'text' ? [{ ...old, text: `${old.text}${more}` }, after] : [old, after];
        put(id, { edits: (was.edits ?? 0) + 1, blocks: swap(fresh) });
      },
      stop: () => put(id, was),
    };
  }

  async function answer(method: string, path: string, raw: string | undefined, params = new URLSearchParams()) {
    if (path === REPORTS_PATH && method === 'GET') return summaries();
    if (path === REPORT_PATH && method === 'GET') {
      const one = controls.list.find((had) => had.id === Number(params.get('id')));
      return one ? yes(one) : no(404, '找不到这份报告，可能已被删除');
    }
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    const { id, title = '', ids = [] } = JSON.parse(raw ?? '{}') as { id?: number; title?: string; ids?: number[] };
    if (path === REPORT_RENAME_PATH) {
      if (!controls.list.some((had) => had.id === id)) return no(404, '找不到这份报告，可能已被删除');
      put(id!, { title });
    }
    if (path === REPORT_PURGE_PATH) controls.trashed = controls.trashed.filter((had) => !ids.includes(had.id));
    if (path === REPORT_REMOVE_PATH) {
      const one = controls.list.find((had) => had.id === id);
      if (!one) return no(404, '找不到这份报告，可能已被删除');
      if (one.state === 'writing') return no(409, '这份报告正在写，请先停止');
      controls.trashed = [one, ...controls.trashed];
      controls.list = controls.list.filter((had) => had !== one);
    }
    if (path === REPORT_RESTORE_PATH) {
      const one = controls.trashed.find((had) => had.id === id);
      if (!one) return no(404, '废纸篓中没有这份报告，可能已彻底删除');
      controls.trashed = controls.trashed.filter((had) => had !== one);
      controls.list = [...controls.list, one].sort((a, b) => (a.began_at < b.began_at ? 1 : -1));
    }
    if (path === REPORT_UNDO_PATH && !undo(id ?? 0)) return no(404, '没有可以撤销的修改');
    moved();
    return summaries();
  }

  /** 开始写一份：列着找到的全部，正文还没有。回它的编号、题目，和一步步要做的 */
  function begin(asked: string) {
    const full = fullReport({ items: items(), prompts: prompts() }), id = next++;
    const others = items().filter((one) => one.source === 'x' && !one.trashed && !full.sources.some((had) => had.item === one)).slice(0, 3).map(itemSource);
    const sources = [...full.sources, ...others], began_at = new Date().toISOString();
    controls.list = [{ id, title: full.title, asked, state: 'writing', began_at, blocks: [], sources }, ...controls.list];
    return {
      id,
      title: full.title,
      blocks: full.blocks.map((_, at) => () => put(id, { blocks: full.blocks.slice(0, at + 1) })),
      check: () => put(id, { checking: true }),
      done: () => put(id, { state: 'done', checking: undefined, sources: full.sources }),
      stop: () => {
        const written = controls.list.find((one) => one.id === id)?.blocks ?? [];
        put(id, { state: 'stopped', checking: undefined, sources: usedIn(written, sources) });
      },
      answer: `写好了，用了 ${full.sources.length} 条。[[r${id}]]\n\n${full.blocks[0]!.text!.replace(CITED, '')}`,
    };
  }

  /** 在访达里显示：假外框不开，检查看 sent */
  const place = (id: number) => (controls.list.some((one) => one.id === id) ? yes({ path: `/假的资料库/报告/${id}.md` }) : no(404, '找不到这份报告，可能已被删除'));
  return { controls, paths: REPORT_PATHS as readonly string[], answer, begin, revise, undo, undoOf, place };
}
