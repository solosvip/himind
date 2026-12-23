// 假外框里的 Telegram 机器人（第 1 段第 26 张工单，照后台 app/Sources/Agent/Phone/TelegramBot.swift 的样子回）：都记在内存里，刷新复原。
// 贴口令：写法不像（不是「数字:一长串」）回 400；像样的过 settle 毫秒连上、等第一句话（bot 是 FAKE_BOT）；检查摆 connectReject 让它回别的错。
// 检查经 window.__fakeShell.telegram 摆布：当手机上发了第一句话（state 改 bound、user 写上）、收过几条、连不上、口令失效。
import { TELEGRAM_PATH, TELEGRAM_PATHS, TELEGRAM_REBIND_PATH, TELEGRAM_REMOVE_PATH, TELEGRAM_TOKEN_PATH, type BotState } from '../phoneProtocol';

export const FAKE_BOT = 'himind_me_bot';

export interface FakeTelegramControls {
  state: BotState;
  bot: string | null;
  user: string | null;
  collected: number;
  /** ISO 8601；还没收过是 null */
  collectedAt: string | null;
  /** failed 时 Telegram 的原话 */
  message: string | null;
  /** 贴口令多久回（毫秒） */
  settle: number;
  /** 贴口令时后台回这个错（null 是照常） */
  connectReject: { status: number; error: string } | null;
  /** 后台收到的口令（检查看送过去的是不是用户贴的那串）；连上以后后台不回它，这里只是记下 */
  token: string | null;
}

type Reply = { status: number; body: unknown };

export function fakeTelegram() {
  const controls: FakeTelegramControls = {
    state: 'off',
    bot: null,
    user: null,
    collected: 0,
    collectedAt: null,
    message: null,
    settle: 400,
    connectReject: null,
    token: null,
  };
  const bot = () => ({
    state: controls.state,
    ...(controls.state !== 'off' && controls.bot ? { bot: controls.bot } : {}),
    ...(controls.user ? { user: controls.user } : {}),
    collected: controls.collected,
    ...(controls.collectedAt ? { collected_at: controls.collectedAt } : {}),
    ...(controls.state === 'failed' && controls.message ? { message: controls.message } : {}),
  });
  const ok = (): Reply => ({ status: 200, body: bot() });
  const field = (raw: string | undefined, name: string): unknown => {
    try {
      return (JSON.parse(raw ?? '') as Record<string, unknown>)[name];
    } catch {
      return undefined;
    }
  };

  async function answer(method: string, path: string, raw: string | undefined): Promise<Reply> {
    if (path === TELEGRAM_PATH) return method === 'GET' ? ok() : { status: 405, body: { error: `${path} 不收 ${method}` } };
    if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    if (path === TELEGRAM_TOKEN_PATH) {
      const token = field(raw, 'token');
      if (typeof token !== 'string') return { status: 400, body: { error: 'token 要写成一段字' } };
      await new Promise((done) => setTimeout(done, controls.settle));
      if (!/^[0-9]{5,16}:[A-Za-z0-9_-]{30,64}$/.test(token.trim())) {
        return { status: 400, body: { error: '口令格式不正确，请完整粘贴 BotFather 提供的口令（数字、冒号和一长串字母）' } };
      }
      if (controls.connectReject) return { status: controls.connectReject.status, body: { error: controls.connectReject.error } };
      Object.assign(controls, { state: 'waiting', bot: FAKE_BOT, user: null, collected: 0, collectedAt: null, token: token.trim() });
      return ok();
    }
    if (path === TELEGRAM_REBIND_PATH) {
      if (controls.state !== 'off') Object.assign(controls, { user: null, state: controls.state === 'bound' ? 'waiting' : controls.state });
      return ok();
    }
    if (path === TELEGRAM_REMOVE_PATH) {
      Object.assign(controls, { state: 'off', bot: null, user: null, collected: 0, collectedAt: null, token: null });
      return ok();
    }
    return { status: 404, body: { error: `没有这个接口：${path}` } };
  }

  return { controls, paths: TELEGRAM_PATHS, answer };
}
