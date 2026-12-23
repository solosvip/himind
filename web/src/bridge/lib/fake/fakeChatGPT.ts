// 假外框里用 ChatGPT 订阅那几条（本机 AI 工具第 05 张，照后台 app/Sources/Agent/ChatGPT/ChatGPTAccount.swift 的样子回）：登没登录记在内存里，刷新复原。
// 「登录」不真去 OpenAI：回一个登录页地址（网页叫外框打开，假外框只记下、不开），等 signInWait 毫秒当成用户在浏览器里登好了；
// signInWait 是 null 就一直等着（看正在等的样子）。「测试」照 limit 演：通了，或者额度用完（429）。
// 检查和小样经 window.__fakeShell.ai.chatgpt 摆布；小样也能在地址后面写 ?chatgpt=<样子> 一上来就是那个样子（scene 那几种）。
import { CHATGPT_CANCEL_PATH, CHATGPT_PATH, CHATGPT_SIGN_IN_PATH, CHATGPT_SIGN_OUT_PATH } from '../chatgptProtocol';

type Reply = { status: number; body: unknown };

export interface FakeChatGPTControls {
  signedIn: boolean;
  email: string;
  /** 登录了，但没给用订阅额度的权限 */
  planOff: boolean;
  signingIn: boolean;
  /** 为什么没登录上、为什么掉了（null 是没有） */
  problem: string | null;
  models: { id: string; name: string }[];
  /** 点登录以后多久当成在浏览器里登好了（毫秒）；null 是一直等着 */
  signInWait: number | null;
  /** 登好以后给不给用订阅额度的权限 */
  grantPlan: boolean;
  /** 测试时说额度用完了 */
  limit: boolean;
  /** 收到的请求（路） */
  asked: string[];
}

/** 小样一上来的样子：没登录、正在等浏览器、登录好了、没给权限、登录过期了、额度用完了 */
export const CHATGPT_SCENES = ['out', 'waiting', 'in', 'planOff', 'expired', 'limit'] as const;
export type ChatGPTScene = (typeof CHATGPT_SCENES)[number];

const MODELS = [
  { id: 'gpt-5.5', name: 'GPT-5.5' },
  { id: 'gpt-5.5-mini', name: 'GPT-5.5 mini' },
  { id: 'gpt-5.5-codex', name: 'GPT-5.5 Codex' },
];
const EXPIRED = 'ChatGPT 的登录过期了，请到设置「模型」里重新登录';
const LIMIT = 'ChatGPT 订阅的额度用完了，或者问得太频繁（429）：You have reached your usage limit';

export function fakeChatGPT(scene: ChatGPTScene | null) {
  const signed = scene === 'in' || scene === 'planOff' || scene === 'limit';
  const controls: FakeChatGPTControls = {
    signedIn: signed,
    email: 'someone@example.com',
    planOff: scene === 'planOff',
    signingIn: scene === 'waiting',
    problem: scene === 'expired' ? EXPIRED : null,
    models: signed && scene !== 'planOff' ? MODELS : [],
    signInWait: scene === 'waiting' ? null : 2500,
    grantPlan: true,
    limit: scene === 'limit',
    asked: [],
  };
  let timer: ReturnType<typeof setTimeout> | undefined;

  const state = () => ({
    signed_in: controls.signedIn,
    ...(controls.signedIn && { email: controls.email }),
    plan_off: controls.planOff,
    signing_in: controls.signingIn,
    ...(controls.problem && { problem: controls.problem }),
    models: controls.signedIn ? controls.models : [],
  });
  const stop = () => {
    clearTimeout(timer);
    controls.signingIn = false;
  };

  function signIn(): Reply {
    stop();
    controls.signingIn = true;
    controls.problem = null;
    if (controls.signInWait !== null) {
      timer = setTimeout(() => {
        controls.signingIn = false;
        controls.signedIn = true;
        controls.planOff = !controls.grantPlan;
        controls.models = controls.grantPlan ? MODELS : [];
      }, controls.signInWait);
    }
    const url = 'https://auth.openai.com/api/accounts/authorize?client_id=dynamic_agent_client&agent_name_hint=himind&state=fake';
    return { status: 200, body: { url, state: state() } };
  }

  return {
    controls,
    paths: [CHATGPT_PATH, CHATGPT_SIGN_IN_PATH, CHATGPT_CANCEL_PATH, CHATGPT_SIGN_OUT_PATH],
    /** 功能分给 ChatGPT 能不能问（登录着、给了权限） */
    ready: () => controls.signedIn && !controls.planOff,
    /** 设置里点「测试」 */
    test: (): unknown => {
      if (!controls.signedIn) return { ok: false, seconds: 0, message: controls.problem ?? 'ChatGPT 还没登录：到设置「模型」里登录' };
      if (controls.planOff) return { ok: false, seconds: 0, message: '登录时没给 himind 用订阅额度的权限：到设置「模型」里重新登录，在 OpenAI 的页面上同意' };
      return controls.limit ? { ok: false, seconds: 0.4, message: LIMIT } : { ok: true, seconds: 1.2, message: '' };
    },
    answer(method: string, path: string): Reply {
      controls.asked.push(path);
      if (method === 'GET' && path === CHATGPT_PATH) return { status: 200, body: state() };
      if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
      if (path === CHATGPT_SIGN_IN_PATH) return signIn();
      if (path === CHATGPT_CANCEL_PATH) {
        stop();
        return { status: 200, body: state() };
      }
      if (path === CHATGPT_SIGN_OUT_PATH) {
        stop();
        Object.assign(controls, { signedIn: false, planOff: false, problem: null, models: [] });
        return { status: 200, body: state() };
      }
      return { status: 404, body: { error: `没有这个接口：${path}` } };
    },
  };
}

/** 地址后面的 ?chatgpt=<样子>（小样用）；没写、写错是 null */
export function chatgptScene(search: string): ChatGPTScene | null {
  const asked = new URLSearchParams(search).get('chatgpt');
  return CHATGPT_SCENES.find((one) => one === asked) ?? null;
}
