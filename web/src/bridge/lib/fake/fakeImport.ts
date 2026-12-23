// 假外框里的导入旧推文（第 1 段第 35 张工单，照后台 app/Sources/Agent/Import/OldTweetImporter.swift 的样子回）：记在内存里，刷新复原。
// 检查经 window.__fakeShell.settings.oldTweets 摆布：选文件回 pick 摆的那个（null 是点了取消）；开始时 reject 摆了就照它的原话拒收；
// 开始以后每隔 step 毫秒过 perStep 个对话，其中 existingEvery 个里有一个是本来就有的，过完 total 个就导完了；暂停了停在那里，接着从那里走。
import { IMPORT_PATH, IMPORT_PAUSE_PATH, IMPORT_START_PATH } from '../importProtocol';

export interface FakeImportControls {
  phase: 'idle' | 'running' | 'done' | 'failed';
  path: string | null;
  done: number;
  total: number;
  added: number;
  existing: number;
  unreadable: number;
  paused: boolean;
  message: string | null;
  /** 点「导入旧推文」时外框回哪个文件（null 是点了取消） */
  pick: string | null;
  /** 开始时后台回这句错（null 是照常开始），比如选的不是旧推文数据库 */
  reject: string | null;
  /** 每一步隔多久（毫秒）、过几个对话；每几个里有一个本来就有 */
  step: number;
  perStep: number;
  existingEvery: number;
}

type Reply = { status: number; body: unknown };
type Route = (body: string | undefined) => Reply;

export function fakeImport() {
  const controls: FakeImportControls = {
    phase: 'idle', path: null, done: 0, total: 19_323, added: 0, existing: 0, unreadable: 0, paused: false, message: null,
    pick: '/Users/me/Documents/旧推文/twitter.db', reject: null, step: 400, perStep: 1_500, existingEvery: 50,
  };
  let timer: ReturnType<typeof setTimeout> | null = null;
  const state = () => {
    const { pick: _pick, reject: _reject, step: _step, perStep: _perStep, existingEvery: _every, ...rest } = controls;
    return Object.fromEntries(Object.entries(rest).filter(([, value]) => value !== null));
  };
  const ok = (): Reply => ({ status: 200, body: state() });
  const no = (status: number, error: string): Reply => ({ status, body: { error } });
  const fields = (body: string | undefined): Record<string, unknown> => {
    try {
      const value: unknown = JSON.parse(body ?? '');
      return typeof value === 'object' && value !== null ? (value as Record<string, unknown>) : {};
    } catch {
      return {};
    }
  };

  const tick = () => {
    timer = null;
    if (controls.phase !== 'running' || controls.paused) return;
    const step = Math.min(controls.perStep, controls.total - controls.done);
    const existing = Math.floor(step / controls.existingEvery);
    controls.done += step;
    controls.existing += existing;
    controls.added += step - existing;
    if (controls.done >= controls.total) controls.phase = 'done';
    else timer = setTimeout(tick, controls.step);
  };
  const go = () => {
    if (!timer) timer = setTimeout(tick, controls.step);
  };

  const start: Route = (body) => {
    const { path } = fields(body);
    if (controls.phase === 'running') return no(409, '已有导入正在进行');
    if (typeof path !== 'string' || !path.startsWith('/')) return no(400, 'path 要写旧推文数据库文件的完整路径');
    if (controls.reject) return no(400, controls.reject);
    // 导过同一个文件的接着往后导；换了文件从头来
    if (controls.path !== path) Object.assign(controls, { done: 0, added: 0, existing: 0, unreadable: 0 });
    Object.assign(controls, { phase: 'running', path, paused: false, message: null });
    if (controls.done >= controls.total) controls.phase = 'done';
    else go();
    return ok();
  };
  const pause: Route = (body) => {
    const { paused } = fields(body);
    if (typeof paused !== 'boolean') return no(400, 'paused 要写成 true 或者 false');
    if (controls.phase !== 'running') return no(409, '当前没有正在进行的导入');
    controls.paused = paused;
    if (!paused) go();
    return ok();
  };

  const routes: Record<string, Record<string, Route>> = {
    [IMPORT_PATH]: { GET: ok },
    [IMPORT_START_PATH]: { POST: start },
    [IMPORT_PAUSE_PATH]: { POST: pause },
  };
  return { controls, routes, pick: (): Reply => ({ status: 200, body: { path: controls.pick } }) };
}
