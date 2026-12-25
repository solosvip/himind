// 第一次收星标的那一块要的数据和动作（GitHub这条线第 19 张，HomeStart 用）：星标走到哪一步（和设置里是同一份，隔一会儿问一次），
// 这一回开始了没有、点没点「完成」记在本机网页里，关掉窗口再打开从那一步接着。
import { useEffect, useRef, useState } from 'react';
import type { GitHubStars, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { startOf, type Start } from './start';

const POLL = 3000;
const BEGUN = 'github-start';

type Ask = () => ReturnType<WindowShell['stars']['read']>;

export interface StartHandle {
  start: Start | null;
  stars: GitHubStars | null;
  /** 问过一回了（没问到也算）：之前不说「尚无项目」，免得一闪就换掉 */
  ready: boolean;
  /** 正在等哪一颗按钮的回话 */
  busy: string | null;
  /** 做一件事；回 null 是成了，回一句是为什么没成 */
  tell(name: string, ask: Ask): Promise<string | null>;
  /** 同上，没成的弹提示条 */
  press(name: string, ask: Ask): void;
  finish(): void;
}

export function useStart(shell: WindowShell, none: boolean): StartHandle {
  const [stars, setStars] = useState<GitHubStars | null>(null);
  const [ready, setReady] = useState(false);
  const [begun, setBegun] = useState(() => localStorage.getItem(BEGUN) !== null);
  const [busy, setBusy] = useState<string | null>(null);
  /** 问出去的第几回：按了按钮以后，之前问的回来了也不算 */
  const turn = useRef(0);
  const start = startOf(stars, { none, begun });
  const step = start?.step ?? null;

  useEffect(() => {
    const look = async () => {
      const mine = ++turn.current, result = await shell.stars.read();
      if (result.ok && mine === turn.current) setStars(result.value);
      setReady(true);
    };
    void look();
    if (step === null || step === 'done') return;
    const timer = setInterval(() => document.visibilityState === 'visible' && void look(), POLL);
    return () => clearInterval(timer);
  }, [shell, step]);

  // 走到要收的几步就记下：收完了也留着这一块，等用户点「完成」
  const going = step !== null && step !== 'ask' && step !== 'stuck';
  useEffect(() => {
    if (!going || begun) return;
    localStorage.setItem(BEGUN, '1');
    setBegun(true);
  }, [going, begun]);

  const tell = async (name: string, ask: Ask) => {
    setBusy(name);
    const mine = ++turn.current, result = await ask();
    setBusy(null);
    if (!result.ok) return result.reason === 'offline' ? '无法连接后台，请稍后重试' : result.message;
    if (mine === turn.current) setStars(result.value);
    return null;
  };
  return {
    start,
    stars,
    ready,
    busy,
    tell,
    press: (name, ask) => void tell(name, ask).then((problem) => problem && showToast(problem, { icon: 'alert' })),
    finish: () => {
      localStorage.removeItem(BEGUN);
      setBegun(false);
    },
  };
}
