// 用 ChatGPT 订阅那几条路和回话的格式（本机 AI 工具第 05 张，docs/adr/0017），照后台的 app/Sources/Shared/ChatGPTAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json 的 chatgpt、chatgptProblem、chatgptStarted。登录凭证从不回给网页，只说登没登录、哪个账号。
import { CHATGPT_ID, parseChoices, type AIModelChoice } from './aiProtocol';
import { isFields } from './protocol';

export const CHATGPT_PATH = '/v1/ai/chatgpt';
export const CHATGPT_SIGN_IN_PATH = '/v1/ai/chatgpt/sign-in';
export const CHATGPT_CANCEL_PATH = '/v1/ai/chatgpt/sign-in/cancel';
export const CHATGPT_SIGN_OUT_PATH = '/v1/ai/chatgpt/sign-out';
/** 外框照它转给后台（WindowAPI.forwarded 里也是这几条） */
export const CHATGPT_PATHS: readonly string[] = [CHATGPT_PATH, CHATGPT_SIGN_IN_PATH, CHATGPT_CANCEL_PATH, CHATGPT_SIGN_OUT_PATH];
/** 功能分配里 ChatGPT 的编号（和后台 ChatGPTAPI.id 一样；定义在 aiProtocol，名单读分配时要认它） */
export { CHATGPT_ID };

export interface ChatGPTState {
  signedIn: boolean;
  /** 登录的是哪个账号；没登录、OpenAI 没给是 null */
  email: string | null;
  /** 登录了，但没给 himind 用订阅额度的权限 */
  planOff: boolean;
  /** 正在等浏览器那边登录 */
  signingIn: boolean;
  /** 上回没登录成、登录过期了、断开了：为什么（给人看的）；没有是 null */
  problem: string | null;
  /** 这个账号能用的模型，照 OpenAI 列的顺序（第一个是默认）；没登录是空的 */
  models: AIModelChoice[];
}

/** 开始一回登录：在浏览器里打开的登录页，和那时的状态 */
export interface ChatGPTStarted {
  url: string;
  state: ChatGPTState;
}

const isOptionalText = (value: unknown): value is string | undefined => value === undefined || typeof value === 'string';

export function parseChatGPTState(body: unknown): ChatGPTState | null {
  if (!isFields(body) || typeof body.signed_in !== 'boolean' || typeof body.plan_off !== 'boolean' || typeof body.signing_in !== 'boolean') return null;
  if (!isOptionalText(body.email) || !isOptionalText(body.problem)) return null;
  const models = parseChoices(body.models);
  if (!models) return null;
  return {
    signedIn: body.signed_in,
    email: body.email ?? null,
    planOff: body.plan_off,
    signingIn: body.signing_in,
    problem: body.problem ?? null,
    models,
  };
}

/** 登录页只认 https 的（后台拼的是 OpenAI 的地址；检查里的假 OpenAI 在本机，那时不经这里打开） */
export function parseChatGPTStarted(body: unknown): ChatGPTStarted | null {
  if (!isFields(body) || typeof body.url !== 'string' || !body.url.startsWith('https://')) return null;
  const state = parseChatGPTState(body.state);
  return state && { url: body.url, state };
}
