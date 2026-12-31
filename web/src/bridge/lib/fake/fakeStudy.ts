// 假外框的「自动读取」（后台那边是 /v1/knowledge/study…，样例 app/Tests/Samples/knowledge/study.json）：开关、读到哪了、花了多少、一次存入太多等着确认、补读以前的。
// 都记在内存里，刷新复原。几条在排、几条以前的照 controls 里的数，检查经 window.__fakeShell.study 摆布；读着时一步读好 perStep 条（pace 的「study」管这一步）。
// 页面地址写 ?kbstudy=1 是已经打开、读过一些的样子；不写是关着的。
import type { FakeReply } from './fakePages';
import { STUDY_OLDER_PATH, STUDY_PATH, STUDY_SIGN, type StudyAct, type StudyPick } from '../knowledge/study';
import { later } from './pace';

interface Money {
  paid?: number;
  worth?: number;
}

export interface FakeStudyControls {
  on: boolean;
  offered: boolean;
  today: number;
  waiting: number;
  filling: number;
  held: number;
  failed: number;
  /** 以前收的：哪个来源、哪个分类、几条 */
  olderItems: { source: string; category: number | null; count: number }[];
  items: number;
  each: Money | null;
  week: { used: number; resets: string } | null;
  stopped: string | null;
  paused: string | null;
  until: string | null;
  picked: StudyPick | null;
  perStep: number;
  /** 发来过的 */
  acts: StudyAct[];
  /** 这几条里没读过的几条（小窗问） */
  unread(keys: readonly string[]): number;
  /** 摆成这样，推一声 */
  put(change: Partial<FakeStudyControls>): void;
}

const WEEK_LATER = 3 * 86_400_000;
const no = (status: number, error: string): FakeReply => ({ status, body: { error } });

export function fakeStudy(push: (ids: string[]) => void) {
  const on = new URLSearchParams(globalThis.location?.search ?? '').has('kbstudy');
  const read = new Set<string>();
  const controls: FakeStudyControls = {
    on, offered: true, today: on ? 4 : 0, waiting: 0, filling: 0, held: 0, failed: 0,
    olderItems: [
      { source: 'x', category: 1, count: 96 }, { source: 'x', category: 2, count: 41 }, { source: 'x', category: null, count: 83 },
      { source: 'wechat', category: 1, count: 24 }, { source: 'wechat', category: null, count: 38 }, { source: 'xhs', category: 3, count: 52 },
      { source: 'web', category: null, count: 17 }, { source: 'file', category: 2, count: 9 },
    ],
    items: on ? 38 : 0, each: on ? { worth: 0.12 } : null, week: on ? { used: 0.37, resets: new Date(Date.now() + WEEK_LATER).toISOString() } : null,
    stopped: null, paused: null, until: null, picked: null, perStep: 20, acts: [],
    unread: (keys) => (controls.on ? keys.filter((key) => !read.has(key)).length : 0),
    put(change) {
      Object.assign(controls, change);
      push([STUDY_SIGN]);
    },
  };
  const older = ({ sources, categories }: StudyPick) =>
    controls.olderItems.filter(({ source, category }) =>
      (!sources.length || sources.includes(source)) && (!categories.length || (category !== null && categories.includes(category))));
  const sum = (all: readonly { count: number }[]) => all.reduce((total, one) => total + one.count, 0);
  const times = (money: Money | null, count: number) =>
    money && Object.fromEntries(Object.entries(money).map(([name, value]) => [name, (value as number) * count]));
  const state = () => {
    const { today, waiting, filling, held, failed, items, each, week, stopped, paused, until } = controls;
    const stuck = stopped ? { stopped } : paused && controls.on ? { paused } : null, why = stuck && { ...stuck, ...(until ? { until } : {}) };
    return {
      on: controls.on, offered: controls.offered, today, waiting, filling, held, failed, older: sum(controls.olderItems),
      month: { items, ...(items && each ? { money: times(each, items) } : {}) }, ...(each ? { each } : {}), ...(week ? { week } : {}), ...why,
    };
  };
  const go = () =>
    later('study', () => {
      if (!controls.on || !controls.waiting || controls.stopped || controls.paused) return;
      const done = Math.min(controls.waiting, controls.perStep);
      Object.assign(controls, {
        waiting: controls.waiting - done, filling: Math.max(0, controls.filling - done), today: controls.today + done, items: controls.items + done,
        each: controls.each ?? { worth: 0.12 },
      });
      push([STUDY_SIGN]);
      if (controls.waiting) go();
    });
  /** 点补读以前有哪些，停下时没读的放回去 */
  let before: FakeStudyControls['olderItems'] = [];
  const stop = () => {
    if (!controls.filling) return;
    Object.assign(controls, { waiting: controls.waiting - controls.filling, filling: 0, olderItems: before });
  };
  const act = (asked: StudyAct): FakeReply => {
    controls.acts.push(asked);
    const more = asked.action === 'fill' || asked.action === 'read';
    if (more && !controls.on) return no(409, '尚未打开自动读取，请在设置的「知识库」中打开');
    switch (asked.action) {
      case 'on': controls.on = true; break;
      case 'off': stop(); Object.assign(controls, { on: false, waiting: 0, held: 0 }); break;
      case 'start': Object.assign(controls, { waiting: controls.waiting + controls.held, held: 0 }); break;
      case 'skip': controls.olderItems = [...controls.olderItems, { source: 'x', category: null, count: controls.held }]; controls.held = 0; break;
      case 'fill': {
        const chosen = older(asked), count = sum(chosen);
        before = controls.olderItems;
        Object.assign(controls, {
          olderItems: before.filter((one) => !chosen.includes(one)), waiting: controls.waiting + count, filling: controls.filling + count,
          picked: { sources: asked.sources, categories: asked.categories },
        });
        break;
      }
      case 'stop': stop(); break;
      case 'read': for (const key of asked.keys) read.add(key); controls.waiting += asked.keys.length; break;
      case 'retry': Object.assign(controls, { waiting: controls.waiting + controls.failed, failed: 0, stopped: null, paused: null }); break;
    }
    if (controls.waiting) go();
    push([STUDY_SIGN]);
    return { status: 200, body: state() };
  };

  return {
    controls,
    answer(method: string, path: string, query: URLSearchParams, raw: string | undefined): FakeReply | null {
      if (path === STUDY_OLDER_PATH && method === 'GET') {
        const list = (name: string) => (query.get(name) ?? '').split(',').filter(Boolean);
        const by = <K extends string | number>(key: (one: FakeStudyControls['olderItems'][number]) => K | null) => {
          const counts = new Map<K, number>();
          for (const one of controls.olderItems) {
            const id = key(one);
            if (id !== null) counts.set(id, (counts.get(id) ?? 0) + one.count);
          }
          return [...counts].map(([id, count]) => ({ id, count }));
        };
        const count = sum(older({ sources: list('sources'), categories: list('categories').map(Number) }));
        const lists = { sources: by((one) => one.source), categories: by((one) => one.category) };
        return { status: 200, body: { count, ...lists, ...(controls.picked ? { picked: controls.picked } : {}) } };
      }
      if (path !== STUDY_PATH) return null;
      return method === 'POST' ? act(JSON.parse(raw || '{}') as StudyAct) : { status: 200, body: state() };
    },
  };
}
