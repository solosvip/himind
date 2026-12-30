// 翻译外文推文（第 1 段第 23 张工单，后台的 TranslateAPI）：点「翻译」时发，回重算好的详情（detailProtocol.ts），网页照它换上中文。
// part 是 main（第一条、推文串、它们引用的、作者补充一次翻完）或一条评论的推文编号（别人的评论各自点），
// 或者 comments: 后面接几条评论的编号、逗号隔开（评论区的「全部翻译」几条一组要，Reddit这条线第 09 张）。
// 还没给「外文翻译」选模型时后台回 428，这边读成 reason 'unset'，提示条带「去设置」。
// 新存进来的外文后台自己翻（待定第 274 张）：开没开、翻到哪了、补翻以前的，走 AUTO_TRANSLATE_PATH。
import type { ImportWire } from './importProtocol';
import { isCount, isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const TRANSLATE_PATH = '/v1/items/translate';
/** 翻译视频的文字稿（待定第 29 张，文字稿卡片右上角的「翻译」）：正文和转文字一样（哪条收藏的哪个视频），回这个视频的文字稿；没选模型一样回 428 */
export const TRANSCRIPT_TRANSLATE_PATH = '/v1/items/transcribe/translate';
export const AUTO_TRANSLATE_PATH = '/v1/translating';
export const NO_MODEL_STATUS = 428;
export const TRANSLATE_MAIN = 'main';
const COMMENTS = 'comments:';

/** 几条评论一回翻的 part */
export const translateComments = (ids: readonly string[]) => COMMENTS + ids.join(',');
/** part 是几条评论一回翻的：那几条的编号；不是 null */
export const commentIdsOf = (part: string): string[] | null => (part.startsWith(COMMENTS) ? part.slice(COMMENTS.length).split(',').filter(Boolean) : null);

export const translateBody = (id: number, part: string) => ({ id, part });

export interface AutoTranslate {
  /** 以后存进来的自己翻 */
  on: boolean;
  /** 还没翻、也没排上的（以前存的，关着时存的）：收藏几条、提示词几条，一共多少个字母 */
  items: number;
  prompts: number;
  letters: number;
  /** 排着的，其中补翻的几条 */
  waiting: number;
  filling: number;
  /** 没翻成的 */
  failed: number;
  /** 整队停住了，要用户去改：为什么 */
  stopped: string | null;
  /** 自己会好的：在等什么、等到几点 */
  held: string | null;
  until: Date | null;
}

/** on、off 以后存的自己翻不翻；fill 以前存的也翻；stop 补翻停下，新存的照旧翻；retry 没翻成的、停住的再来 */
export type AutoTranslateAction = 'on' | 'off' | 'fill' | 'stop' | 'retry';

export interface AutoTranslateApi {
  read(): Promise<Result<AutoTranslate>>;
  act(action: AutoTranslateAction): Promise<Result<AutoTranslate>>;
}

export function autoTranslateApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): AutoTranslateApi {
  return {
    read: () => get(AUTO_TRANSLATE_PATH, [], parseAutoTranslate, '翻译进度'),
    act: (action) => send('POST', AUTO_TRANSLATE_PATH, { action }, parseAutoTranslate, '翻译进度'),
  };
}

const words = (value: unknown) => (typeof value === 'string' && value ? value : null);

export function parseAutoTranslate(body: unknown): AutoTranslate | null {
  if (!isFields(body) || typeof body.on !== 'boolean') return null;
  const { on, items, prompts, letters, waiting, filling, failed } = body;
  if (!isCount(items) || !isCount(prompts) || !isCount(letters) || !isCount(waiting) || !isCount(filling) || !isCount(failed)) return null;
  return { on, items, prompts, letters, waiting, filling, failed, stopped: words(body.stopped), held: words(body.held), until: parseTime(body.until) ?? null };
}
