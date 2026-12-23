// 用 ChatGPT 订阅那几条怎么发（后台的 ChatGPTAPI，本机 AI 工具第 05 张；chatgptProtocol.ts）。shell.ts 把它要的几样（要一回、改一回）交过来。
import {
  CHATGPT_CANCEL_PATH,
  CHATGPT_PATH,
  CHATGPT_SIGN_IN_PATH,
  CHATGPT_SIGN_OUT_PATH,
  parseChatGPTStarted,
  parseChatGPTState,
  type ChatGPTStarted,
  type ChatGPTState,
} from './chatgptProtocol';
import type { Result } from './shell';

/** ChatGPT 订阅：登没登录、开始登录（回登录页地址，网页交给 openLink 在浏览器里打开）、不等了、退出登录。
 * 正在等浏览器那边登录时 state 的 signingIn 是 true；隔一会儿 state 一次，变回 false 就是有结果了（登上了，或者 problem 说为什么没登上） */
export interface ChatGPTApi {
  state(): Promise<Result<ChatGPTState>>;
  signIn(): Promise<Result<ChatGPTStarted>>;
  cancel(): Promise<Result<ChatGPTState>>;
  signOut(): Promise<Result<ChatGPTState>>;
}

export interface ChatGPTWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}

export function chatgptApi({ get, send }: ChatGPTWire): ChatGPTApi {
  return {
    state: () => get(CHATGPT_PATH, [], parseChatGPTState, 'ChatGPT 登录'),
    signIn: () => send('POST', CHATGPT_SIGN_IN_PATH, {}, parseChatGPTStarted, 'ChatGPT 登录'),
    cancel: () => send('POST', CHATGPT_CANCEL_PATH, {}, parseChatGPTState, 'ChatGPT 登录'),
    signOut: () => send('POST', CHATGPT_SIGN_OUT_PATH, {}, parseChatGPTState, 'ChatGPT 登录'),
  };
}
