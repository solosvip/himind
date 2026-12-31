// 设置「收集」用的路和回话的格式（第 1 段第 25 张工单），照后台的 app/Sources/Shared/PhoneAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// iPhone 的快捷指令把链接记进提醒事项里的「himind」列表，后台打开以后看着它，收下的当场就删：
// X 的链接收下；公众号的文章进窗口里的收件箱（PhoneApi.waiting，Telegram 发来的也进去）；还不支持的网站悄悄记着，哪儿都不提。
// Telegram 机器人（第 26 张工单，照 app/Sources/Shared/TelegramAPI.swift）：用户在 BotFather 建一个机器人，把口令贴进来；第一个给机器人发话的账号 himind 从此只认它。
// 口令只往后台送，后台从不回给网页。
// 字段名在线上用下划线、时间是 ISO 8601；读进来换成网页这边的写法，有一处读不懂就整个算读不懂。
import { isCount, isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const PHONE_INBOX_PATH = '/v1/phone/inbox';
/** 收件箱那一页：要名单、移出去、撤销 */
export const WAITING_PATH = '/v1/phone/waiting';
export const REMOVE_WAITING_PATH = '/v1/phone/waiting/remove';
export const RESTORE_WAITING_PATH = '/v1/phone/waiting/restore';
/** 没收成的、停着的再试一回（只有 himind 自己去收的有） */
export const RETRY_WAITING_PATH = '/v1/phone/waiting/retry';
/** 在窗口里贴的 GitHub 项目网址：和手机发来的走同一条队（GitHub这条线第 12 张） */
export const ADD_WAITING_PATH = '/v1/phone/waiting/add';
/** 系统设置 › 隐私与安全性 › 提醒事项（外框只认这一个系统设置的地址） */
export const PRIVACY_SETTINGS = 'x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders';

/** off 没打开；checking 刚打开、还在等用户允许；watching 开着；no_icloud 这台 Mac 的 iCloud 没开提醒事项；denied 系统不让读；failed 别的出错 */
export const INBOX_STATES = ['off', 'checking', 'watching', 'no_icloud', 'denied', 'failed'] as const;
export type InboxState = (typeof INBOX_STATES)[number];

export interface PhoneInbox {
  on: boolean;
  state: InboxState;
  /** failed 时的原话 */
  message: string | null;
  /** 打开以来收下了几条，上次收下是什么时候（还没收过是 null） */
  collected: number;
  collectedAt: Date | null;
  /** 快捷指令的 iCloud 链接和照它画的二维码（data: 地址）；还没有链接时是 null */
  shortcut: string | null;
  qr: string | null;
}

/** himind 自己去收的走到哪了（GitHub这条线第 05 张：GitHub 的项目）：queued 排着；running 正在收；paused 整队停着，到 until 自己接着；failed 没收成 */
export const FETCH_STATES = ['queued', 'running', 'paused', 'failed'] as const;

export interface WaitingFetch {
  state: (typeof FETCH_STATES)[number];
  /** 为什么停着、为什么没收成；paused、failed 才有 */
  why: string | null;
  until: Date | null;
  /** 点「重试」有没有用：GitHub 说了等到几点的，提前去也是白去 */
  canRetry: boolean;
}

/** 收件箱那一页的一条：手机发来、还没存下的链接，和跟着 GitHub 星标没收成的项目 */
export interface WaitingLink {
  /** 哪个来源 */
  source: string;
  url: string;
  receivedAt: Date;
  from: 'iPhone' | 'Telegram' | 'GitHub 星标' | 'GitHub 首页' | '其他 AI' | '助手';
  /** 哪个网站（只有网页有，短链接写它跳到的网站）；别的来源是 null */
  site: string | null;
  /** himind 自己去收的走到哪了；要在 Chrome 里打开的是 null */
  fetch: WaitingFetch | null;
}

/** 手机收集（WindowShell.phone）：收件箱那一页的名单、移出去、撤销、重试（都回改完的名单）、用 Chrome 打开一条；收件箱现在怎样、打开关掉、拒绝过读 iCloud 云盘时打开系统设置那一页；
 *  Telegram 机器人现在怎样、贴口令连上、换一个账号、断开 */
export interface PhoneApi {
  inbox(): Promise<Result<PhoneInbox>>;
  turn(on: boolean): Promise<Result<PhoneInbox>>;
  openPrivacy(): void;
  waiting(): Promise<Result<WaitingLink[]>>;
  removeWaiting(url: string): Promise<Result<WaitingLink[]>>;
  restoreWaiting(url: string): Promise<Result<WaitingLink[]>>;
  retryWaiting(url: string): Promise<Result<WaitingLink[]>>;
  /** 收一个 GitHub 项目（贴的网址）；已经收过的不进名单 */
  addWaiting(url: string): Promise<Result<WaitingLink[]>>;
  openInChrome(url: string): Promise<Result<true>>;
  bot(): Promise<Result<TelegramBot>>;
  connect(token: string): Promise<Result<TelegramBot>>;
  rebind(): Promise<Result<TelegramBot>>;
  disconnect(): Promise<Result<TelegramBot>>;
}

const optionalText = (value: unknown) => (value === undefined || value === null ? null : typeof value === 'string' && value ? value : undefined);

const FROM = { inbox: 'iPhone', telegram: 'Telegram', stars: 'GitHub 星标', window: 'GitHub 首页', assistant: '其他 AI', helper: '助手' } as const;

/** 没有的是 null，读不懂的是 undefined */
function parseFetch(body: unknown): WaitingFetch | null | undefined {
  if (body === undefined || body === null) return null;
  if (!isFields(body) || typeof body.can_retry !== 'boolean') return undefined;
  const state = FETCH_STATES.find((one) => one === body.state);
  const why = optionalText(body.why);
  const until = body.until === undefined || body.until === null ? null : (parseTime(body.until) ?? undefined);
  if (!state || why === undefined || until === undefined) return undefined;
  if ((state === 'paused' || state === 'failed') && why === null) return undefined;
  return { state, why, until, canRetry: body.can_retry };
}

export function parseWaiting(body: unknown): WaitingLink[] | null {
  if (!isFields(body) || !Array.isArray(body.links)) return null;
  const links: WaitingLink[] = [];
  for (const one of body.links as unknown[]) {
    if (!isFields(one) || typeof one.source !== 'string' || typeof one.url !== 'string' || !/^https?:\/\//.test(one.url)) return null;
    const receivedAt = parseTime(one.received_at);
    const from = typeof one.via === 'string' && Object.hasOwn(FROM, one.via) ? FROM[one.via as keyof typeof FROM] : null;
    const site = optionalText(one.site);
    const fetch = parseFetch(one.fetch);
    if (!receivedAt || !from || site === undefined || fetch === undefined) return null;
    links.push({ source: one.source, url: one.url, receivedAt, from, site, fetch });
  }
  return links;
}

export function parsePhoneInbox(body: unknown): PhoneInbox | null {
  if (!isFields(body)) return null;
  const { on, state, collected } = body;
  const known = INBOX_STATES.find((one) => one === state);
  if (typeof on !== 'boolean' || !known || !isCount(collected)) return null;
  const collectedAt = body.collected_at === undefined || body.collected_at === null ? null : (parseTime(body.collected_at) ?? undefined);
  const message = optionalText(body.message);
  const shortcut = optionalText(body.shortcut);
  const qr = optionalText(body.qr);
  if (collectedAt === undefined || message === undefined || shortcut === undefined || qr === undefined) return null;
  if (qr !== null && !qr.startsWith('data:image/png;base64,')) return null;
  return { on, state: known, message, collected, collectedAt, shortcut, qr };
}

export const TELEGRAM_PATH = '/v1/phone/telegram';
export const TELEGRAM_TOKEN_PATH = '/v1/phone/telegram/token';
export const TELEGRAM_REBIND_PATH = '/v1/phone/telegram/rebind';
export const TELEGRAM_REMOVE_PATH = '/v1/phone/telegram/remove';
export const TELEGRAM_PATHS = [TELEGRAM_PATH, TELEGRAM_TOKEN_PATH, TELEGRAM_REBIND_PATH, TELEGRAM_REMOVE_PATH];
/** 在 Telegram 里建机器人的地方 */
export const BOT_FATHER = 'https://t.me/BotFather';

/** off 还没贴口令；waiting 等用户发第一句话；bound 认了一个账号；unreachable 连不上 Telegram；bad_token 口令不对了；failed Telegram 回了别的错 */
export const BOT_STATES = ['off', 'waiting', 'bound', 'unreachable', 'bad_token', 'failed'] as const;
export type BotState = (typeof BOT_STATES)[number];

export interface TelegramBot {
  state: BotState;
  /** 机器人的用户名（不带 @）；还没贴口令是 null */
  bot: string | null;
  /** 认的那个账号（@用户名 或名字）；还没认是 null */
  user: string | null;
  collected: number;
  collectedAt: Date | null;
  /** failed 时 Telegram 的原话 */
  message: string | null;
}

export function parseTelegramBot(body: unknown): TelegramBot | null {
  if (!isFields(body)) return null;
  const known = BOT_STATES.find((one) => one === body.state);
  if (!known || !isCount(body.collected)) return null;
  const collectedAt = body.collected_at === undefined || body.collected_at === null ? null : (parseTime(body.collected_at) ?? undefined);
  const bot = optionalText(body.bot);
  const user = optionalText(body.user);
  const message = optionalText(body.message);
  if (collectedAt === undefined || bot === undefined || user === undefined || message === undefined) return null;
  if (known !== 'off' && bot === null) return null;
  return { state: known, bot, user, collected: body.collected, collectedAt, message };
}

/** 机器人在 Telegram 里的地址（点了打开和它的对话） */
export const botLink = (bot: string) => `https://t.me/${encodeURIComponent(bot)}`;
