// 侧栏底部几件后台自己做的活（从 HiGitHub 导入、写项目介绍）怎么问写到哪了：一进来问一回（在设置里点了开始，从设置回来侧栏是重新画的）、
// 后台重新连上时再问；有活时隔三秒问一次，没活不问。read、active、nudge 要用不变的那一个（写在组件外面，或者 useCallback）。
// 在详情里点了就开始的活（重做封面），侧栏那时没在问：nudge 是「有人点了」，来了马上问一回。
import { useEffect, useState } from 'react';
import type { Result, WindowShell } from '../../bridge';

const POLL_MS = 3000;

type Read<T> = (shell: WindowShell) => Promise<Result<T>>;
type Nudge = (listener: () => void) => () => void;

/** 有活时写到哪了，没活是 null；第二个是操作完换上新的 */
export function useJobState<T>(shell: WindowShell, read: Read<T>, active: (now: T) => boolean, nudge?: Nudge): [T | null, (now: T) => void] {
  const [now, setNow] = useState<T | null>(null);
  const busy = now !== null && active(now);
  useEffect(() => {
    let live = true;
    const ask = () => void read(shell).then((result) => live && result.ok && setNow(result.value));
    ask();
    const off = shell.subscribe((event) => {
      if (event.type === 'agent' && event.online) ask();
    });
    const quiet = nudge?.(ask);
    return () => {
      live = false;
      off();
      quiet?.();
    };
  }, [shell, read, nudge]);
  useEffect(() => {
    if (!busy) return;
    let live = true;
    const timer = setInterval(() => {
      if (document.visibilityState === 'visible') void read(shell).then((result) => live && result.ok && setNow(result.value));
    }, POLL_MS);
    return () => {
      live = false;
      clearInterval(timer);
    };
  }, [shell, read, busy]);
  return [busy ? now : null, setNow];
}
