// 假外框里从 HiGitHub 导入那几条（GitHub这条线第 06 张，照后台 app/Sources/Agent/Import/HiGitHub/ 的样子回）：都记在内存里，刷新复原。
// 检查经 window.__fakeShell.higithub 摆布：选文件回 pick 摆的那个（null 是点了取消）；看一眼回 look 摆的，reject 摆了就照它的原话拒收；
// 开始以后一步过 perStep 个，过完了说明书一步下 readmesStep 个；pace 的「importHiGitHub」「readmes」管这两样。
import {
  HIGITHUB_LOOK_PATH, HIGITHUB_PATH, HIGITHUB_PATHS, HIGITHUB_READMES_PATH, HIGITHUB_START_PATH, type HiGitHubImport, type HiGitHubTally,
} from '../higithubProtocol';
import { later } from './pace';

export interface FakeHiGitHubControls extends Omit<HiGitHubImport, 'until'> {
  /** ISO 8601 */
  until: string | null;
  /** 点「选择文件」时外框回哪个文件 */
  pick: string | null;
  /** 看一眼、开始时后台回这句错（null 是照常），比如选的不是 HiGitHub 的导出 */
  reject: string | null;
  look: { exportedAt: string | null; active: HiGitHubTally; archived: HiGitHubTally; matched: number; fresh: string[]; unreadable: number };
  perStep: number;
  readmesStep: number;
}

type Reply = { status: number; body: unknown };

export function fakeHiGitHub() {
  const controls: FakeHiGitHubControls = {
    phase: 'idle', total: 0, done: 0, added: 0, had: 0, unreadable: 0, message: null, left: 0, missing: 0, paused: false, held: null, until: null,
    pick: '/Users/me/Downloads/higithub-export-2026-12-24.json', reject: null, perStep: 100, readmesStep: 60,
    look: {
      exportedAt: '2026-12-24T02:00:00Z', active: { total: 357, had: 12, intros: 355, covers: 340 }, archived: { total: 8, had: 0, intros: 8, covers: 2 },
      matched: 11, fresh: ['台灯与照明'], unreadable: 0,
    },
  };
  let filling = false;
  const ok = (): Reply => {
    const { phase, total, done, added, had, unreadable, message, left, missing, paused, held, until } = controls;
    const stopped = left > 0 && !paused && held;
    return {
      status: 200,
      body: {
        phase, total, done, added, had, unreadable, left, missing, paused,
        ...(message ? { message } : {}), ...(stopped ? { held, ...(until ? { until } : {}) } : {}),
      },
    };
  };
  const no = (status: number, error: string): Reply => ({ status, body: { error } });

  const fill = () => {
    if (filling || controls.paused || controls.held || !controls.left) return;
    filling = true;
    later('readmes', () => {
      filling = false;
      if (controls.paused || controls.held) return;
      controls.left = Math.max(controls.left - controls.readmesStep, 0);
      fill();
    });
  };
  const move = () =>
    later('importHiGitHub', () => {
      if (controls.phase !== 'running') return;
      controls.done = Math.min(controls.done + controls.perStep, controls.total);
      controls.had = Math.min(controls.done, controls.look.active.had);
      controls.added = controls.done - controls.had;
      if (controls.done < controls.total) return void move();
      Object.assign(controls, { phase: 'done', left: controls.left + controls.added });
      fill();
    });

  async function answer(method: string, path: string, raw: string | undefined): Promise<Reply> {
    const wanted = path === HIGITHUB_PATH ? 'GET' : 'POST';
    if (method !== wanted) return no(405, `${path} 不收 ${method}`);
    if (path === HIGITHUB_PATH) return ok();
    const body = JSON.parse(raw ?? '{}') as Record<string, unknown>;
    if (path === HIGITHUB_READMES_PATH) {
      if (body.action === 'retry') Object.assign(controls, { left: controls.left + controls.missing, missing: 0 });
      else controls.paused = body.action === 'pause';
      if (body.action !== 'pause') controls.held = null;
      fill();
      return ok();
    }
    if (typeof body.path !== 'string' || !body.path.startsWith('/')) return no(400, 'path 要写导出文件的完整路径');
    if (controls.reject) return no(400, controls.reject);
    const { exportedAt, active, archived, matched, fresh, unreadable } = controls.look;
    if (path === HIGITHUB_LOOK_PATH) {
      return { status: 200, body: { path: body.path, ...(exportedAt ? { exported_at: exportedAt } : {}), active, archived, matched, fresh, unreadable } };
    }
    if (path !== HIGITHUB_START_PATH) return no(404, `没有这个接口：${path}`);
    if (controls.phase === 'running') return no(409, '导入正在进行');
    const total = active.total + (body.archived === true ? archived.total : 0);
    Object.assign(controls, { phase: 'running', total, done: 0, added: 0, had: 0, unreadable, message: null });
    move();
    return ok();
  }

  return { controls, paths: HIGITHUB_PATHS, answer, pick: (): Reply => ({ status: 200, body: { path: controls.pick } }) };
}
