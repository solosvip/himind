// 假外框里助手写的报告（助手第 06 张，照后台 app/Sources/Agent/Assistant/ReportRoutes.swift 的样子回）：记在内存里，刷新复原。
// 平常有编好的三份：写全的、只凭知识库的、写到一半停下的（reportSamples.ts）；什么都没收过时一份都没有。
// 在聊天里说「写成报告」就再写一份（fakeAssistant.ts 叫 begin），一步写出一块，最后核对。检查经 window.__fakeShell.reports 摆布。
import { REPORT_PATH, REPORT_PATHS, REPORT_REMOVE_PATH, REPORT_RESTORE_PATH, REPORTS_PATH } from '../reportProtocol';
import type { WireItem } from '../protocol';
import type { WirePrompt } from './promptSamples';
import { fullReport, itemSource, shortReport, type WireReport } from './reportSamples';

export interface FakeReportsControls {
  /** 新的在前 */
  list: WireReport[];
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
/** 开头那段答，去掉记号 */
const leadOf = ({ blocks }: WireReport) => blocks[0]?.text?.replace(CITED, '').replaceAll('**', '');

/** 写进去了的那几条：和后台一样，停下的也只列用到的 */
function usedIn(blocks: WireReport['blocks'], sources: WireReport['sources']) {
  const text = JSON.stringify(blocks);
  return sources.filter(({ key }) => ['|', ']', '"'].some((end) => text.includes(key + end)));
}

export function fakeReports({ items, prompts, moved }: FakeReportsAround) {
  let list: WireReport[] | null = null, gone: WireReport[] = [], next = 4;
  const ago = (days: number) => new Date(Date.now() - days * DAY).toISOString();
  const start = (): WireReport[] => {
    if (new URLSearchParams(globalThis.location?.search ?? '').has('empty')) return [];
    const full = fullReport({ items: items(), prompts: prompts() }), brief = shortReport();
    return [
      { id: 3, ...full, state: 'done', began_at: ago(0) },
      { id: 2, ...brief, state: 'done', began_at: ago(2) },
      { id: 1, ...brief, title: '出门几天，盆里的花谁来浇', state: 'stopped', began_at: ago(9), blocks: brief.blocks.slice(0, 1), sources: brief.sources.slice(0, 2) },
    ];
  };
  const controls: FakeReportsControls = {
    get list() {
      return (list ??= start());
    },
    set list(now) {
      list = now;
    },
    change(id, change) {
      controls.list = controls.list.map((one) => (one.id === id ? change(one) : one));
      moved();
    },
  };
  const yes = (body: unknown) => ({ status: 200, body }), no = (status: number, error: string) => ({ status, body: { error } });
  const summary = (one: WireReport) =>
    ({ id: one.id, title: one.title, state: one.state, began_at: one.began_at, lead: leadOf(one), used: one.sources.length });
  const summaries = () => yes({ reports: controls.list.map(summary) });

  async function answer(method: string, path: string, raw: string | undefined, params = new URLSearchParams()) {
    if (path === REPORTS_PATH && method === 'GET') return summaries();
    if (path === REPORT_PATH && method === 'GET') {
      const one = controls.list.find((had) => had.id === Number(params.get('id')));
      return one ? yes(one) : no(404, '找不到这份报告，可能已被删除');
    }
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    const { id } = JSON.parse(raw ?? '{}') as { id?: number };
    if (path === REPORT_REMOVE_PATH) {
      const one = controls.list.find((had) => had.id === id);
      if (!one) return no(404, '找不到这份报告，可能已被删除');
      if (one.state === 'writing') return no(409, '这份报告正在写，请先停止');
      gone = [...gone, one];
      controls.list = controls.list.filter((had) => had !== one);
    }
    if (path === REPORT_RESTORE_PATH) {
      const one = gone.find((had) => had.id === id);
      if (!one) return no(404, '找不到这份报告，可能已超过 30 天');
      gone = gone.filter((had) => had !== one);
      controls.list = [...controls.list, one].sort((a, b) => b.id - a.id);
    }
    moved();
    return summaries();
  }

  /** 开始写一份：列着找到的全部，正文还没有。回它的编号、题目，和一步步要做的 */
  function begin(asked: string) {
    const full = fullReport({ items: items(), prompts: prompts() }), id = next++;
    const others = items().filter((one) => one.source === 'x' && !one.trashed && !full.sources.some((had) => had.item === one)).slice(0, 3).map(itemSource);
    const sources = [...full.sources, ...others], began_at = new Date().toISOString();
    controls.list = [{ id, title: full.title, asked, state: 'writing', began_at, blocks: [], sources }, ...controls.list];
    const put = (change: Partial<WireReport>) => void (controls.list = controls.list.map((one) => (one.id === id ? { ...one, ...change } : one)));
    return {
      id,
      title: full.title,
      blocks: full.blocks.map((_, at) => () => put({ blocks: full.blocks.slice(0, at + 1) })),
      check: () => put({ checking: true }),
      done: () => put({ state: 'done', checking: undefined, sources: full.sources }),
      stop: () => {
        const written = controls.list.find((one) => one.id === id)?.blocks ?? [];
        put({ state: 'stopped', checking: undefined, sources: usedIn(written, sources) });
      },
      answer: `写好了，用了 ${full.sources.length} 条。[[r${id}]]\n\n${full.blocks[0]!.text!.replace(CITED, '')}`,
    };
  }

  return { controls, paths: REPORT_PATHS as readonly string[], answer, begin };
}
