// 手机收集那几条怎么发（第 1 段第 25、26 张工单）：iPhone 收件箱、Telegram 机器人；收件箱那一页（公众号这条线第 09 张）。
// shell.ts 把它要的几样（要一回、改一回、打开地址、用 Chrome 打开）交过来。
import {
  ADD_WAITING_PATH,
  parsePhoneInbox,
  parseTelegramBot,
  parseWaiting,
  PHONE_INBOX_PATH,
  PRIVACY_SETTINGS,
  REMOVE_WAITING_PATH,
  RESTORE_WAITING_PATH,
  RETRY_WAITING_PATH,
  TELEGRAM_PATH,
  TELEGRAM_REBIND_PATH,
  TELEGRAM_REMOVE_PATH,
  TELEGRAM_TOKEN_PATH,
  WAITING_PATH,
  type PhoneApi,
} from './phoneProtocol';
import type { Result } from './shell';

export type { PhoneApi };

export interface PhoneWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  /** 叫外框打开一个地址 */
  open(url: string): void;
  /** 叫外框用 Chrome 打开一个地址，没装 Chrome 回原因 */
  openInChrome(url: string): Promise<Result<true>>;
}

export function phoneApi({ get, send, open, openInChrome }: PhoneWire): PhoneApi {
  return {
    inbox: () => get(PHONE_INBOX_PATH, [], parsePhoneInbox, '手机收件箱'),
    turn: (on) => send('PUT', PHONE_INBOX_PATH, { on }, parsePhoneInbox, '手机收件箱'),
    openPrivacy: () => open(PRIVACY_SETTINGS),
    waiting: () => get(WAITING_PATH, [], parseWaiting, '收件箱'),
    removeWaiting: (url) => send('POST', REMOVE_WAITING_PATH, { url }, parseWaiting, '收件箱'),
    restoreWaiting: (url) => send('POST', RESTORE_WAITING_PATH, { url }, parseWaiting, '收件箱'),
    retryWaiting: (url) => send('POST', RETRY_WAITING_PATH, { url }, parseWaiting, '收件箱'),
    addWaiting: (url) => send('POST', ADD_WAITING_PATH, { url }, parseWaiting, '收件箱'),
    openInChrome,
    bot: () => get(TELEGRAM_PATH, [], parseTelegramBot, 'Telegram 机器人'),
    connect: (token) => send('POST', TELEGRAM_TOKEN_PATH, { token }, parseTelegramBot, 'Telegram 机器人'),
    rebind: () => send('POST', TELEGRAM_REBIND_PATH, {}, parseTelegramBot, 'Telegram 机器人'),
    disconnect: () => send('POST', TELEGRAM_REMOVE_PATH, {}, parseTelegramBot, 'Telegram 机器人'),
  };
}
