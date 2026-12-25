// 跟着 GitHub 星标用的路和回话的格式（GitHub这条线第 07 张，docs/adr/0023），照后台的 app/Sources/Shared/GitHubStarsAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json。设置「收集」里填一次 GitHub 用户名，himind 先数一遍点过多少个星、已经收了多少，
// 用户选剩下的收不收；之后每十五分钟看一眼星标列表，新点的自己收进来。只读密钥只往后台送，后台从不回给网页。
import { isCount, isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const STARS_PATH = '/v1/github/stars';
export const STARS_USER_PATH = '/v1/github/stars/user';
export const STARS_START_PATH = '/v1/github/stars/start';
export const STARS_LOOK_PATH = '/v1/github/stars/look';
export const STARS_KEY_PATH = '/v1/github/stars/key';
export const STARS_REMOVE_PATH = '/v1/github/stars/remove';
export const STARS_LOG_PATH = '/v1/github/stars/log';
export const STARS_PATHS = [STARS_PATH, STARS_USER_PATH, STARS_START_PATH, STARS_LOOK_PATH, STARS_KEY_PATH, STARS_REMOVE_PATH, STARS_LOG_PATH];
/** 去 GitHub 建只读密钥的那一页：名字、权限（只有「看点了哪些星」这一样）、不过期先填好 */
export const NEW_STARS_KEY =
  'https://github.com/settings/personal-access-tokens/new?name=himind&description=Read+my+starred+repositories&expires_in=none&starring=read';
/** GitHub 设置里「主页设为私密」那个勾在的一页 */
export const GITHUB_PROFILE_SETTINGS = 'https://github.com/settings/profile';

/** off 没填用户名；counting 头一回从头数一遍；choosing 数完了，等用户选剩下的收不收；following 跟着 */
export const STARS_STAGES = ['off', 'counting', 'choosing', 'following'] as const;
export type StarsStage = (typeof STARS_STAGES)[number];

/** 最近一回没看成，为什么：没有这个人；主页私密看不到；密钥不管用了；太频繁；断网；GitHub 自己出错 */
export const STARS_TROUBLES = ['no_user', 'hidden', 'bad_key', 'too_fast', 'offline', 'down'] as const;
export type StarsTrouble = (typeof STARS_TROUBLES)[number];

export interface GitHubStars {
  stage: StarsStage;
  on: boolean;
  /** 没填过是 null */
  user: string | null;
  hasKey: boolean;
  /** 正在数：数到第几个 */
  counted: number | null;
  /** 点过几个星；数的时候其中几个 himind 里已经有了 */
  total: number | null;
  kept: number | null;
  /** 还排着几个没收 */
  left: number;
  /** 选了「只收以后点的」，当时没收的还有几个 */
  skipped: number;
  /** 跟着星标收了几个 */
  got: number;
  looking: boolean;
  /** 上次看成的时间 */
  lookedAt: Date | null;
  trouble: StarsTrouble | null;
  /** 什么时候再看一次；只在出了问题时有 */
  until: Date | null;
  /** 排着的停着没收：为什么、到几点接着 */
  paused: string | null;
  pausedUntil: Date | null;
}

/** 跟着 GitHub 星标（WindowShell.stars）：现在怎样、开关、填用户名、选剩下的收不收、现在看一次、填密钥（空字是删掉）、移除；都回改完的样子 */
export interface StarsApi {
  read(): Promise<Result<GitHubStars>>;
  turn(on: boolean): Promise<Result<GitHubStars>>;
  follow(user: string): Promise<Result<GitHubStars>>;
  start(all: boolean): Promise<Result<GitHubStars>>;
  look(): Promise<Result<GitHubStars>>;
  setKey(key: string): Promise<Result<GitHubStars>>;
  remove(): Promise<Result<GitHubStars>>;
  /** 最近收了、归档了哪几个，没收成的为什么，最近的在前（第 17 张） */
  log(): Promise<Result<StarLogEntry[]>>;
}

/** saved 收下了；archived 取消了星标、归档了；failed 没收成 */
export const STAR_LOG_KINDS = ['saved', 'archived', 'failed'] as const;
export interface StarLogEntry {
  kind: (typeof STAR_LOG_KINDS)[number];
  /** 「作者/项目」 */
  name: string;
  at: Date;
  problem: string | null;
}

export function parseStarLog(body: unknown): StarLogEntry[] | null {
  if (!isFields(body) || !Array.isArray(body.entries)) return null;
  const all: StarLogEntry[] = [];
  for (const raw of body.entries) {
    if (!isFields(raw) || typeof raw.name !== 'string') return null;
    const kind = STAR_LOG_KINDS.find((one) => one === raw.kind), at = parseTime(raw.at), problem = raw.problem ?? null;
    if (!kind || !at || (problem !== null && typeof problem !== 'string')) return null;
    all.push({ kind, name: raw.name, at, problem });
  }
  return all;
}

/** 没有的是 null，读不懂的是 undefined */
const optional = <T,>(value: unknown, read: (value: unknown) => T | null | undefined): T | null | undefined =>
  value === undefined || value === null ? null : (read(value) ?? undefined);
const text = (value: unknown) => (typeof value === 'string' && value ? value : null);
const count = (value: unknown) => (isCount(value) ? value : null);

export function parseStars(body: unknown): GitHubStars | null {
  if (!isFields(body)) return null;
  const { on, has_key: hasKey, looking, left, skipped, got } = body;
  const stage = STARS_STAGES.find((one) => one === body.stage);
  if (!stage || typeof on !== 'boolean' || typeof hasKey !== 'boolean' || typeof looking !== 'boolean') return null;
  if (!isCount(left) || !isCount(skipped) || !isCount(got)) return null;
  const user = optional(body.user, text);
  const [counted, total, kept] = [body.counted, body.total, body.kept].map((one) => optional(one, count));
  const [lookedAt, until, pausedUntil] = [body.looked_at, body.until, body.paused_until].map((one) => optional(one, parseTime));
  const trouble = optional(body.trouble, (value) => STARS_TROUBLES.find((one) => one === value));
  const paused = optional(body.paused, text);
  if (user === undefined || counted === undefined || total === undefined || kept === undefined || lookedAt === undefined) return null;
  if (until === undefined || pausedUntil === undefined || trouble === undefined || paused === undefined) return null;
  if (stage !== 'off' && user === null) return null;
  return { stage, on, user, hasKey, counted, total, kept, left, skipped, got, looking, lookedAt, trouble, until, paused, pausedUntil };
}
