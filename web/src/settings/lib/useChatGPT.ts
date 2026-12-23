// 设置「模型」里 ChatGPT 订阅的登录（本机 AI 工具第 05、11 张）：读登录状态；点登录叫后台开始，把 OpenAI 的登录页交给浏览器打开；
// 等浏览器那边时每秒问一回，等完了登上了就说一声——头一回登上弹「正在使用你的 ChatGPT 订阅」（OpenAI 规定，只弹一回，记在本机网页里）。
import { useCallback, useEffect, useRef, useState } from 'react';
import { type ChatGPTState, type Result, type WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { chatgptLook } from './chatgpt';
import { useRemote, valueOf } from './useRemote';

/** 等浏览器那边时多久问一回 */
const WAIT_POLL = 1000;
/** 弹过「正在使用你的 ChatGPT 订阅」记在这里 */
const WELCOMED = 'himind.chatgpt.welcomed';

const welcomed = () => {
  try {
    return localStorage.getItem(WELCOMED) === '1';
  } catch {
    return false;
  }
};
const rememberWelcomed = () => {
  try {
    localStorage.setItem(WELCOMED, '1');
  } catch {
    // 存不下（存储被关）就下回再弹一次，不影响别的
  }
};

export type ChatGPTLogin = ReturnType<typeof useChatGPT>;

export function useChatGPT(shell: WindowShell, online: boolean | null) {
  const { remote, reload, set } = useRemote('ChatGPT 登录', () => shell.chatgpt.state(), { online });
  const state = valueOf(remote);
  /** 这回点登录时 OpenAI 的登录页（浏览器里关掉了能再打开）；从别处进来时在等的没有它 */
  const [url, setUrl] = useState<string | null>(null);
  const [welcome, setWelcome] = useState(false);
  /** 是在这一页点的登录：等完了才说一声 */
  const started = useRef(false);
  const waiting = state?.signingIn === true;

  useEffect(() => {
    if (!waiting) return;
    const timer = setInterval(() => void reload(), WAIT_POLL);
    return () => clearInterval(timer);
  }, [waiting, reload]);

  useEffect(() => {
    if (waiting || !started.current || !state) return;
    started.current = false;
    setUrl(null);
    if (chatgptLook(state) !== 'ready') return;
    if (welcomed()) showToast(`已登录 ChatGPT${state.email ? `（${state.email}）` : ''}`);
    else setWelcome(true);
  }, [waiting, state]);

  const done = useCallback(
    (result: Result<ChatGPTState>, after?: (state: ChatGPTState) => void) => {
      if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，未能修改' : `修改失败：${result.message}`, { icon: 'alert' });
      set(result.value);
      after?.(result.value);
    },
    [set],
  );

  const signIn = async () => {
    const result = await shell.chatgpt.signIn();
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，未能登录' : `无法开始登录：${result.message}`, { icon: 'alert' });
    started.current = true;
    setUrl(result.value.url);
    set(result.value.state);
    shell.openLink(result.value.url);
  };
  const cancel = async () => {
    started.current = false;
    setUrl(null);
    done(await shell.chatgpt.cancel());
  };

  return {
    state,
    /** 读不到时为什么（没读到过才用得上） */
    failed: remote.state === 'error' ? remote.message : null,
    url,
    welcome,
    signIn,
    /** 浏览器里关掉了：再打开同一个登录页；没有（从别处进来时在等的）就重新开始 */
    reopen: () => (url ? shell.openLink(url) : void signIn()),
    cancel,
    closeWelcome: () => {
      rememberWelcomed();
      setWelcome(false);
    },
  };
}
