// 打开一条时向后台要它的详情（推文串、引用、评论、原尺寸图片的地址）：打开就要；后台说这一条变了（插件又存了一次、图下好了）、
// 后台重新连上时再要一次，换上新的那份时页面不跳（同一条的详情只是多了东西）。要到之前、没要到时页面照列表里那一行先画出来。
import { useCallback, useEffect, useRef, useState } from 'react';
import type { Detail, Item, Shell } from '../../bridge';

export type DetailState =
  | { phase: 'loading' }
  | { phase: 'ready'; detail: Detail }
  /** 后台没开：等它起来自己再要 */
  | { phase: 'offline' }
  /** 后台开着但没要到（原始数据读不懂、这一条只剩链接……） */
  | { phase: 'failed'; message: string };

/** put：别处已经拿到了新的一份（翻译回的重算好的详情，第 23 张工单），直接换上；在它之前发出去还没回的那几次不再算数 */
export function useDetail(shell: Shell, item: Item): [DetailState, (detail: Detail) => void] {
  const [state, setState] = useState<DetailState>({ phase: 'loading' });
  const id = item.id;
  const skip = item.needsCompletion;
  // 后到的那次回话才算数：连着变了两次，先发的那次晚回来时不把新的盖掉
  const asked = useRef(0);
  useEffect(() => {
    if (skip) return;
    let alive = true;
    const ask = () => {
      const mine = ++asked.current;
      void shell.detail(id).then((result) => {
        if (!alive || mine !== asked.current) return;
        if (result.ok) setState({ phase: 'ready', detail: result.value });
        // 已经有一份了，再要没要到时留着旧的（后台一时没开不让页面变空）
        else setState((now) => (now.phase === 'ready' ? now : result.reason === 'offline' ? { phase: 'offline' } : { phase: 'failed', message: result.message }));
      });
    };
    ask();
    // 订阅时外框先补说一次后台在不在：那一次不算「重新连上」，只有从不在到在才再要
    let online: boolean | null = null;
    const off = shell.subscribe((event) => {
      if (event.type === 'changed' && (event.ids === null || event.ids.includes(id))) ask();
      if (event.type === 'agent') {
        if (event.online && online === false) ask();
        online = event.online;
      }
    });
    return () => {
      alive = false;
      off();
    };
  }, [shell, id, skip]);
  const put = useCallback(
    (detail: Detail) => {
      if (detail.id !== id) return;
      asked.current += 1;
      setState({ phase: 'ready', detail });
    },
    [id],
  );
  return [state, put];
}
