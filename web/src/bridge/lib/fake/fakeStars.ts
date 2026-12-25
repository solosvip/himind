// 假外框里跟着 GitHub 星标那一条（GitHub这条线第 07 张，照后台 app/Sources/Agent/GitHubStars/StarFollower.swift 的样子回）：都记在内存里，刷新复原。
// 填用户名：写法不像的、叫 no-such-reader 的回 400；别的先「正在统计」，数完停在等用户选；选了把剩下的收进来，一会儿就收完。
// 检查经 window.__fakeShell.stars 摆布：点过几个、已经有几个、出了什么问题、停在哪一步；pace 的「stars」管数完、看完、收完那几下。
import {
  STARS_KEY_PATH, STARS_LOG_PATH, STARS_LOOK_PATH, STARS_PATH, STARS_PATHS, STARS_REMOVE_PATH, STARS_START_PATH, STARS_USER_PATH,
  type StarsStage, type StarsTrouble,
} from '../starsProtocol';
import { later, pause } from './pace';

export interface FakeStarsControls {
  stage: StarsStage;
  on: boolean;
  user: string | null;
  /** 存着的只读密钥（检查看送过去的是不是用户贴的那串）；后台不回它 */
  key: string | null;
  counted: number;
  total: number;
  kept: number;
  left: number;
  skipped: number;
  got: number;
  looking: boolean;
  /** ISO 8601；还没看过是 null */
  lookedAt: string | null;
  trouble: StarsTrouble | null;
  until: string | null;
  paused: string | null;
  pausedUntil: string | null;
  /** 填用户名、填密钥时后台回这个错（null 是照常） */
  reject: { status: number; error: string } | null;
  /** 同步记录，照后台写的样子 */
  log: { kind: string; name: string; at: string; problem?: string }[];
}

type Reply = { status: number; body: unknown };

const NOTHING = {
  stage: 'off', on: false, user: null, key: null, counted: 0, total: 128, kept: 5, left: 0, skipped: 0, got: 0, looking: false, lookedAt: null,
  trouble: null, until: null, paused: null, pausedUntil: null, reject: null, log: [],
} as const satisfies FakeStarsControls;

export function fakeStars() {
  const controls: FakeStarsControls = { ...NOTHING, log: [] };
  const status = () => {
    const { stage, on, user, key, counted, total, kept, left, skipped, got, looking, lookedAt, trouble, until, paused, pausedUntil } = controls;
    const known = stage === 'choosing' || stage === 'following';
    return {
      stage, on, has_key: key !== null, left, skipped, got, looking,
      ...(user ? { user } : {}),
      ...(stage === 'counting' ? { counted } : {}),
      ...(known ? { total, kept } : {}),
      ...(lookedAt ? { looked_at: lookedAt } : {}),
      ...(on && trouble ? { trouble, ...(until ? { until } : {}) } : {}),
      ...(paused && left ? { paused, ...(pausedUntil ? { paused_until: pausedUntil } : {}) } : {}),
    };
  };
  const ok = (): Reply => ({ status: 200, body: status() });
  const wrong = (error: string): Reply => ({ status: 400, body: { error } });

  /** 看一次：数完停在等用户选，跟着的看完就完 */
  function look() {
    if (!controls.on || controls.stage === 'choosing' || controls.trouble) return;
    controls.looking = true;
    later('stars', () => {
      if (!controls.looking || controls.trouble) return;
      controls.looking = false;
      controls.lookedAt = new Date().toISOString();
      if (controls.stage === 'counting') controls.stage = controls.total > controls.kept ? 'choosing' : 'following';
    });
  }

  function start(all: boolean) {
    const waiting = controls.stage === 'choosing' ? controls.total - controls.kept : controls.skipped;
    controls.stage = 'following';
    if (!all) {
      controls.skipped = waiting;
      return;
    }
    Object.assign(controls, { left: controls.left + waiting, skipped: 0 });
    later('stars', () => {
      controls.got += controls.left;
      controls.left = 0;
    });
  }

  async function answer(method: string, path: string, raw: string | undefined): Promise<Reply> {
    const wanted = path === STARS_PATH ? ['GET', 'PUT'] : path === STARS_LOG_PATH ? ['GET'] : ['POST'];
    if (!wanted.includes(method)) return { status: 405, body: { error: `${path} 不收 ${method}` } };
    if (path === STARS_LOG_PATH) return { status: 200, body: { entries: controls.log } };
    if (method === 'GET') return ok();
    let body: Record<string, unknown>;
    try {
      body = JSON.parse(raw ?? '') as Record<string, unknown>;
    } catch {
      return wrong('正文不是合法的 JSON');
    }
    if (path === STARS_PATH) {
      if (typeof body.on !== 'boolean') return wrong('on 要写 true 或 false');
      Object.assign(controls, { on: body.on, looking: false, trouble: null });
      look();
    }
    if (path === STARS_USER_PATH || path === STARS_KEY_PATH) {
      await pause('stars');
      if (controls.reject) return { status: controls.reject.status, body: { error: controls.reject.error } };
    }
    if (path === STARS_USER_PATH) {
      const user = String(body.user).trim().replace(/^(https?:\/\/)?(www\.)?github\.com\//i, '').replace(/^@/, '').replace(/[/?#].*$/, '');
      if (!/^[a-z0-9][a-z0-9-]{0,38}$/i.test(user)) return wrong('用户名格式不正确：只包含字母、数字和连字符，也可以粘贴 GitHub 主页地址');
      if (user === 'no-such-reader') return wrong(`GitHub 上没有「${user}」这个用户，请核对后重试`);
      const { total, kept, trouble } = controls;
      Object.assign(controls, NOTHING, { total, kept, trouble, stage: 'counting', on: true, user });
      look();
    }
    if (path === STARS_START_PATH) start(body.all === true);
    if (path === STARS_LOOK_PATH && controls.trouble !== 'too_fast') {
      controls.trouble = null;
      look();
    }
    if (path === STARS_KEY_PATH) {
      const key = String(body.key).trim();
      if (key && !/^\w{20,255}$/.test(key)) return wrong('密钥格式不正确，请完整粘贴 GitHub 提供的密钥');
      Object.assign(controls, { key: key || null, trouble: null });
      look();
    }
    if (path === STARS_REMOVE_PATH) Object.assign(controls, NOTHING);
    return ok();
  }

  return { controls, paths: STARS_PATHS, answer };
}
