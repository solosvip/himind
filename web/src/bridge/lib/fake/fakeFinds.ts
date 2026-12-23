// 假外框里「新建分类以后在尚未归类里找一遍」（快速决策和技能第 15 张，照后台 app/Sources/Agent/Window/FindRoutes.swift 回）：
// 检查经 window.__fakeShell.filing.finds 摆那几行（finds），点了什么记在 calls；后台问的进度、找到哪几条由检查用 progress 推，像后台每问完一条说一声。
import { CLOSE_FIND_PATH, FINDS_PATH, START_FIND_PATH, STOP_FIND_PATH, type FindState } from '../findProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';

export interface FakeFind {
  category: number;
  state: FindState | 'closed';
  asked: number;
  total: number;
  /** 后台判断够有把握的那几条：还尚未归类、不在废纸篓里的才列出来 */
  found: number[];
  problem?: string;
  /** 正等着接口缓过来：照后台写（until 是 ISO 时间） */
  waiting?: { until: string; why: 'busy' | 'server' | 'offline' };
}

export interface FakeFindControls {
  finds: FakeFind[];
  /** 网页点过的 */
  calls: { act: 'start' | 'stop' | 'close'; categories: number[]; again: boolean }[];
  /** 后台又问完了一条：改进度（找完了写 done），说这几条变了 */
  progress(category: number, change: Partial<FakeFind>, ids?: number[]): void;
}

export function fakeFinds(hooks: { items(): WireItem[]; changed(ids: number[]): void }) {
  const controls: FakeFindControls = {
    finds: [],
    calls: [],
    progress(category, change, ids = []) {
      controls.finds = controls.finds.map((one) => (one.category === category ? { ...one, ...change } : one));
      hooks.changed(ids);
    },
  };
  const wire = () => {
    const open = hooks.items().filter((one) => !one.trashed && !(one.categories ?? []).length);
    const finds = controls.finds.flatMap((one) => {
      const found = open.filter((item) => one.found.includes(item.id)).sort((a, b) => b.id - a.id);
      if (one.state === 'closed' || (one.state === 'offered' && !one.total) || (one.state === 'done' && !found.length)) return [];
      const { category, state, asked, total, problem, waiting } = one;
      return [{ category, state, asked, total, found, ...(problem ? { problem } : {}), ...(waiting && state === 'finding' ? { waiting } : {}) }];
    });
    return { status: 200, body: { finds } };
  };
  return {
    controls,
    answer(method: string, path: string, body?: string): FakeReply | null {
      if (path === FINDS_PATH && method === 'GET') return wire();
      if (method !== 'POST' || ![START_FIND_PATH, STOP_FIND_PATH, CLOSE_FIND_PATH].includes(path)) return null;
      const sent = JSON.parse(body || '{}') as { categories?: number[]; again?: boolean };
      const categories = sent.categories ?? [];
      if (!categories.length) return { status: 400, body: { error: 'categories 要一串分类的编号' } };
      const act = path === START_FIND_PATH ? 'start' : path === STOP_FIND_PATH ? 'stop' : 'close';
      controls.calls.push({ act, categories, again: sent.again === true });
      controls.finds = controls.finds.map((one) => {
        if (!categories.includes(one.category)) return one;
        if (act === 'close') return { ...one, state: 'closed' };
        if (act === 'stop') return one.state === 'finding' ? { ...one, state: 'stopped' } : one;
        const resume = one.state === 'stopped' && !sent.again;
        return { ...one, state: 'finding', problem: undefined, waiting: undefined, ...(resume ? {} : { asked: 0 }) };
      });
      return wire();
    },
  };
}
