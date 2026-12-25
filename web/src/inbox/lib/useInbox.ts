// 收件箱的名单：一进来要一回；收藏有变动（在 Chrome 里打开、插件存好了）、后台又在了就再要；手机发来新的不算收藏变动，窗口露着时隔几秒也要一回。
// 移出去、撤销都照后台回的名单画。没要到就留着上回的。
import { useEffect, useState } from 'react';
import type { Result, WaitingLink, WindowShell } from '../../bridge';
import { newest } from '../../shared';

/** 窗口露着时隔多久要一回 */
const POLL_MS = 5000;

export interface InboxHandle {
  links: readonly WaitingLink[];
  /** 移出去；回它成没成 */
  remove(url: string): Promise<Result<unknown>>;
  /** 撤销移出，放回原来的位置 */
  restore(url: string): Promise<Result<unknown>>;
  /** 没收成的、停着的再试一回 */
  retry(url: string): Promise<Result<unknown>>;
  /** 收一个 GitHub 项目：首页的输入框里贴的网址（GitHub这条线第 12 张） */
  add(url: string): Promise<Result<unknown>>;
}

export function useInbox(shell: WindowShell): InboxHandle {
  const [links, setLinks] = useState<readonly WaitingLink[]>([]);
  /** 晚回来的旧名单不盖掉新的（刚移出去的又冒出来） */
  const [turns] = useState(newest);
  const take = async (asked: Promise<Result<WaitingLink[]>>) => {
    const mine = turns.ask();
    const result = await asked;
    if (turns.take(mine, result.ok) && result.ok) setLinks(result.value);
    return result;
  };
  useEffect(() => {
    const ask = () => {
      if (document.visibilityState === 'visible') void take(shell.phone.waiting());
    };
    ask();
    const timer = setInterval(() => turns.waiting() || ask(), POLL_MS);
    document.addEventListener('visibilitychange', ask);
    const off = shell.subscribe((event) => {
      if (event.type === 'changed' || (event.type === 'agent' && event.online)) ask();
    });
    return () => {
      turns.skip();
      clearInterval(timer);
      document.removeEventListener('visibilitychange', ask);
      off();
    };
  }, [shell, turns]);
  return {
    links,
    remove: (url) => take(shell.phone.removeWaiting(url)),
    restore: (url) => take(shell.phone.restoreWaiting(url)),
    retry: (url) => take(shell.phone.retryWaiting(url)),
    add: (url) => take(shell.phone.addWaiting(url)),
  };
}
