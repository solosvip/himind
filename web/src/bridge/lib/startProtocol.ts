// 「开始使用」清单（第 1 段第 36 张第二件）：侧栏下面那一行要的，照后台的 app/Sources/Shared/StartAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json 的 start、requestStart、hideStart。
// 六件照顺序：装浏览器插件、手机收集、备份、AI 模型、导入旧推文、语义搜索；每一件做没做后台照资料库里记着的算。关掉记在资料库里。有一处读不懂就整个算读不懂。
import { isFields } from './protocol';
import type { Result } from './shell';

export const START_PATH = '/v1/start';

export const START_KEYS = ['plugin', 'phone', 'github', 'backup', 'ai', 'old_tweets', 'semantic'] as const;
export type StartKey = (typeof START_KEYS)[number];

export interface StartState {
  /** 照 START_KEYS 的顺序，一件一个 */
  items: { key: StartKey; done: boolean }[];
  /** 用户关掉了清单 */
  hidden: boolean;
}

export interface StartApi {
  read(): Promise<Result<StartState>>;
  /** 关掉清单；false 是再打开（提示条上点「撤销」） */
  setHidden(hidden: boolean): Promise<Result<StartState>>;
}

export function parseStart(body: unknown): StartState | null {
  if (!isFields(body) || typeof body.hidden !== 'boolean' || !Array.isArray(body.items)) return null;
  const items: StartState['items'] = [];
  for (const raw of body.items) {
    const key = isFields(raw) ? START_KEYS.find((known) => known === raw.key) : undefined;
    if (!key || !isFields(raw) || typeof raw.done !== 'boolean') return null;
    items.push({ key, done: raw.done });
  }
  return { items, hidden: body.hidden };
}

export function startApi(shell: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): StartApi {
  return {
    read: () => shell.get(START_PATH, [], parseStart, '「开始使用」清单'),
    setHidden: (hidden) => shell.send('PUT', START_PATH, { hidden }, parseStart, '「开始使用」清单'),
  };
}
