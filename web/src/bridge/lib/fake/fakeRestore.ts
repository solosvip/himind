// 假外框里的从备份还原（第 1 段第 30 张工单，照后台 app/Sources/Agent/Restore/Restorer.swift 的样子回）。检查经 window.__fakeShell.backup.restore 摆布。
// 找一找回 checked 摆的那个（不摆是找到了昨天那一份）；开始以后照真后台一步步走：拿回数据库（fraction 一点点涨）→ 后台重开（restart）→
// 一条条下收藏里的文件（done 涨到 total）→ 逐个核对 → 好了。暂停了停在那里，接着从那里走。
// 真后台把进度记在资料库里，后台重开、网页整页重开都接着；这里记在 sessionStorage（检查做完要清掉，见 web/checks/restore.sh），整页重开后接着走。
import { RESTORE_CHECK_PATH, RESTORE_PATH, RESTORE_PAUSE_PATH, RESTORE_START_PATH, RESTORING } from '../restoreProtocol';
import { later, paceControls } from './pace';

export const FAKE_RESTORE_KEY = 'himind.fake.restore';

export interface FakeRestoreControls {
  phase: 'idle' | 'database' | 'restart' | 'files' | 'verify' | 'done' | 'failed';
  /** 不能还原时说为什么（假外框里有收藏，默认不能；检查要还原先摆成 null） */
  blocked: string | null;
  snapshot_time: string | null;
  done: number;
  total: number;
  paused: boolean;
  message: string | null;
  mismatched: number | null;
  fraction: number | null;
  /** 找一找回什么（null 是找到了昨天那一份）；macs 是那里有几个资料库的（备份整理第 02 张） */
  checked: { ok: boolean; message?: string; field?: string; time?: string; files?: number; bytes?: number; macs?: FakeRestoreMac[] } | null;
  /** 网页最后一回送来的正文（检查看送的对不对；真后台不回密码） */
  sent: Record<string, unknown> | null;
}

export interface FakeRestoreMac {
  library: string;
  name?: string;
  time: string;
  files?: number;
  bytes?: number;
}

type Reply = { status: number; body: unknown };

const YESTERDAY = () => new Date(Date.now() - 86_400_000).toISOString();

/** 重开之前做到哪了；停住的（检查用 pace 停的），重开以后照旧停着 */
function saved(): Partial<FakeRestoreControls> {
  try {
    const { held, ...rest } = JSON.parse(sessionStorage.getItem(FAKE_RESTORE_KEY) ?? '{}') as Partial<FakeRestoreControls> & { held?: boolean };
    if (held) paceControls.hold('restoreLibrary');
    return rest;
  } catch {
    return {};
  }
}

export function fakeRestore() {
  const controls: FakeRestoreControls = {
    phase: 'idle', blocked: '资料库中已有 12 条收藏。从备份还原仅适用于空资料库（如更换 Mac 时）', snapshot_time: null, done: 0, total: 6, paused: false, message: null,
    mismatched: null, fraction: null, checked: null, sent: null,
    ...saved(),
  };
  const keep = () => {
    try {
      const { checked: _checked, sent: _sent, ...rest } = controls;
      sessionStorage.setItem(FAKE_RESTORE_KEY, JSON.stringify({ ...rest, held: paceControls.held('restoreLibrary') }));
    } catch {
      // 存不了就不接着
    }
  };
  const state = () => {
    const { checked: _checked, sent: _sent, ...rest } = controls;
    return Object.fromEntries(Object.entries(rest).filter(([, value]) => value !== null));
  };
  const ok = (): Reply => ({ status: 200, body: state() });
  const no = (status: number, error: string): Reply => ({ status, body: { error } });

  let waiting = false;
  /** 能往前走：在做、没暂停、没断（message 写着断在哪；检查把它拿掉以后，网页再来问一回就接着走） */
  const moving = () => !controls.paused && !(controls.phase === 'files' && controls.message) && RESTORING.includes(controls.phase);
  /** 往前走一步 */
  function tick() {
    waiting = false;
    if (!moving()) return;
    if (controls.phase === 'database') {
      controls.fraction = Math.min(1, (controls.fraction ?? 0) + 0.25);
      if (controls.fraction >= 1) Object.assign(controls, { phase: 'restart', fraction: null });
    } else if (controls.phase === 'restart') {
      controls.phase = 'files';
    } else if (controls.phase === 'files') {
      controls.done = Math.min(controls.total, controls.done + 1);
      if (controls.done >= controls.total) controls.phase = 'verify';
    } else if (controls.phase === 'verify') {
      Object.assign(controls, { phase: 'done', mismatched: 0, blocked: `资料库中已有 ${controls.total} 条收藏。从备份还原仅适用于空资料库（如更换 Mac 时）` });
    }
    keep();
    schedule();
  }
  function schedule() {
    if (waiting || !moving()) return;
    waiting = true;
    later('restoreLibrary', tick);
  }
  schedule();

  function answer(method: string, path: string, body: Record<string, unknown>): Reply {
    if (path === RESTORE_PATH) {
      schedule();
      return method === 'GET' ? ok() : no(405, `${path} 不收 ${method}`);
    }
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    if (path === RESTORE_CHECK_PATH) {
      controls.sent = body;
      return { status: 200, body: controls.checked ?? { ok: true, time: YESTERDAY(), files: 3456, bytes: 1_288_490_188 } };
    }
    if (path === RESTORE_START_PATH) {
      controls.sent = body;
      if (RESTORING.includes(controls.phase)) return no(409, '正在还原');
      if (controls.blocked) return no(409, controls.blocked);
      if (controls.checked && !controls.checked.ok) return no(400, controls.checked.message ?? '未找到备份');
      const chosen = controls.checked?.macs?.find((one) => one.library === body.library);
      if (body.library !== undefined && !chosen) return no(400, '此处已没有所选 Mac 的备份，请重新查找');
      const time = chosen?.time ?? controls.checked?.time ?? YESTERDAY();
      Object.assign(controls, { phase: 'database', fraction: 0, snapshot_time: time, done: 0, paused: false, message: null, mismatched: null });
      keep();
      schedule();
      return ok();
    }
    if (path === RESTORE_PAUSE_PATH) {
      if (controls.phase !== 'files' && controls.phase !== 'verify') return no(409, controls.phase === 'database' ? '正在还原数据库，请在完成后再暂停' : '当前没有正在进行的还原');
      if (typeof body.paused !== 'boolean') return no(400, 'paused 要写成 true 或者 false');
      controls.paused = body.paused;
      keep();
      schedule();
      return ok();
    }
    return no(404, `没有这个接口：${path}`);
  }

  /** 还原期间不备份（真后台 Backups.start 回 409） */
  const restoring = () => RESTORING.includes(controls.phase);
  /** 拿回的数据库换上了：备份密码、备份到哪跟着回来了 */
  const swapped = () => ['files', 'verify', 'done'].includes(controls.phase);
  return { controls, answer, restoring, swapped };
}
