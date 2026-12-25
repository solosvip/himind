// 假外框里重新整理 GitHub 项目那几条（GitHub这条线第 16 张，照后台 app/Sources/Agent/GitHubRework/ 的样子回）：名单记在内存里，刷新复原。
// 能整理的是有介绍的那些；一步整理好 perStep 个（pace 的「rework」管这一步），样本等用户说替换才换上。没给「GitHub 项目介绍」选模型照后台回 428。
// 检查经 window.__fakeShell.rework 摆布：failing 里的项目整理不成，held 摆了就一直等着，stop(原因) 是出了毛病停住。
import type { ProjectIntro } from '../projectIntro';
import type { WireItem } from '../protocol';
import { REWORK_PATH, REWORK_PATHS, REWORK_SAMPLES, REWORK_SAMPLES_PATH, type ReworkMode, type ReworkPhase } from '../reworkProtocol';
import type { FakeArticles } from './fakeArticle';
import { keeping } from './fakeIntros';
import { later } from './pace';

export interface FakeReworkControls {
  /** 样本几个 */
  first: number;
  perStep: number;
  failing: Set<string>;
  held: string | null;
  /** ISO 8601 */
  until: string | null;
  stop(problem: string): void;
}

interface Row {
  id: number;
  name: string;
  sample: boolean;
  state: 'waiting' | 'ready' | 'put' | 'failed';
  fresh?: ProjectIntro;
}
interface Run {
  mode: ReworkMode;
  rest: boolean;
  paused: boolean;
  problem: string | null;
  rows: Row[];
}

type Around = () => { ai: { uses: Record<string, string | undefined> }; items: readonly WireItem[]; articles: FakeArticles };

const PROBLEM = '模型的回复不符合要求：返回的不是完整的 JSON 对象';

export function fakeRework(around: Around, introOf: (item: WireItem) => ProjectIntro | undefined, deliver: (message: unknown) => void) {
  let run: Run | null = null;
  const controls: FakeReworkControls = {
    first: REWORK_SAMPLES, perStep: 4, failing: new Set(), held: null, until: null,
    stop: (problem) => {
      if (run) Object.assign(run, { paused: true, problem });
    },
  };
  const itemOf = (id: number) => around().items.find((item) => item.id === id)!;
  const able = (mode: ReworkMode) =>
    around().items.filter((item) => item.source === 'github' && !item.trashed).flatMap((item) => {
      const intro = introOf(item);
      return intro && (mode === 'all' || !intro.edited.includes('tags')) ? [{ id: item.id, name: item.lead }] : [];
    });

  /** 重写成什么样：三个里有一个和原来一样；自己改过的几样照现在的 */
  const written = (id: number, mode: ReworkMode): ProjectIntro => {
    const now = introOf(itemOf(id))!;
    const tags = id % 3 ? ['开发工具', ...now.tags.slice(0, 1)] : now.tags;
    const whole = { ...now, line: `${now.line.replace(/[。.]$/, '')}，装好就能用`, about: `${now.about}先看这一段就知道合不合用，不必翻完整份说明书。`, tags };
    return keeping(mode === 'all' ? whole : { ...now, tags }, now);
  };
  const put = (row: Row) => {
    const { articles } = around(), saved = articles.get(row.id);
    if (saved?.project) articles.set(row.id, { ...saved, project: { ...saved.project, intro: row.fresh! } });
    row.state = 'put';
    deliver({ type: 'changed', ids: [row.id] });
  };
  const step = () =>
    later('rework', () => {
      if (!run || run.paused || controls.held) return;
      const { rows, mode, rest } = run;
      for (const row of rows.filter((one) => one.state === 'waiting' && (rest || one.sample)).slice(0, controls.perStep)) {
        if (controls.failing.has(row.name)) row.state = 'failed';
        else {
          Object.assign(row, { fresh: written(row.id, mode), state: 'ready' });
          if (rest) put(row);
        }
      }
      if (['sampling', 'running'].includes(phaseOf(run))) step();
    });

  const target = ({ rows, rest }: Run) => rows.filter((row) => rest || row.sample);
  const left = (one: Run) => target(one).filter((row) => row.state === 'waiting').length;
  function phaseOf(one: Run): ReworkPhase {
    if (left(one)) return one.paused ? 'paused' : one.rest ? 'running' : 'sampling';
    return !one.rest && (one.rows.some((row) => row.state === 'ready') || one.rows.length > target(one).length) ? 'sampled' : 'done';
  }
  const state = () => {
    const phase = run && phaseOf(run);
    const plans = run && phase !== 'done' ? [] : (['all', 'tags'] as const).map((mode) => ({ mode, count: able(mode).length }));
    if (!run) return { plans };
    const { held, until } = controls;
    const waits = held && (phase === 'sampling' || phase === 'running') ? { held, ...(until ? { until } : {}) } : {};
    const failed = run.rows.filter((row) => row.state === 'failed').map(({ id, name }) => ({ id, name, problem: PROBLEM }));
    const all = target(run).length;
    return {
      plans,
      run: {
        mode: run.mode, phase, total: run.rows.length, target: all, done: all - left(run), failed, ...waits,
        ...(phase === 'paused' && run.problem ? { problem: run.problem } : {}),
      },
    };
  };
  const ok = () => ({ status: 200, body: state() as unknown });
  const no = (status: number, error: string) => ({ status, body: { error } as unknown });

  async function answer(method: string, path: string, raw: string | undefined) {
    if (method === 'GET' && path === REWORK_PATH) return ok();
    if (method === 'GET' && path === REWORK_SAMPLES_PATH) {
      const ready = run?.rows.filter((row) => row.state === 'ready') ?? [];
      return { status: 200, body: { samples: ready.map(({ id, name, fresh }) => ({ id, name, intro: wire(introOf(itemOf(id))!), fresh: wire(fresh!) })) } };
    }
    if (method !== 'POST' || path !== REWORK_PATH) return no(405, `${path} 不收 ${method}`);
    const act = JSON.parse(raw ?? '{}') as { action: string; mode?: ReworkMode; id?: number };
    if (!['pause', 'finish'].includes(act.action) && !around().ai.uses.projectIntro) {
      return no(428, '未选择模型，请在设置的「AI 功能」中为「GitHub 项目介绍」选择');
    }
    if (act.action === 'start') {
      if (run && phaseOf(run) !== 'done') return no(409, '正在重新整理，请先结束');
      const rows = able(act.mode!);
      if (!rows.length) return no(409, '没有可重新整理的项目');
      const listed = rows.map((one, at): Row => ({ ...one, sample: at < controls.first, state: 'waiting' }));
      run = { mode: act.mode!, rest: false, paused: false, problem: null, rows: listed };
      step();
    } else if (act.action === 'finish') run = null;
    else if (run && act.action === 'pause') run.paused = true;
    else if (run && act.action === 'proceed') {
      if (phaseOf(run) === 'sampled') {
        run.rest = true;
        run.rows.filter((row) => row.state === 'ready').forEach(put);
      }
      Object.assign(run, { paused: false, problem: null });
      step();
    } else if (run && act.action === 'retry') {
      for (const row of run.rows) if (row.state === 'failed' && (act.id === undefined || row.id === act.id)) row.state = 'waiting';
      step();
    }
    return ok();
  }

  return { controls, paths: REWORK_PATHS, answer };
}

/** 后台写的样子 */
const wire = ({ usage, ...intro }: ProjectIntro) =>
  ({ ...intro, ...(usage ? { usage: { forms: usage.forms, self_host: usage.selfHost, needs_key: usage.needsKey } } : {}) });
