// 打开一条视频、文件时向后台要它的详情（第 33 张工单，mediaProtocol.ts）：打开就要；后台说这一条变了、后台重新连上时再要一次。
// 要到之前照列表里那一张、一行先画（标题、封面、文件名）。part：多集的哔哩哔哩视频要看第几集；换一集时先留着上一集的，要到了再换。
import { useEffect, useState } from 'react';
import type { MediaDetail, Shell } from '../../bridge';

export type MediaState = { phase: 'loading' } | { phase: 'ready'; media: MediaDetail } | { phase: 'offline' } | { phase: 'failed'; message: string };

export function useMedia(shell: Shell, id: number, part: number | null = null): MediaState {
  const [state, setState] = useState<MediaState>({ phase: 'loading' });
  useEffect(() => {
    let alive = true;
    // 后到的那次回话才算数
    let asked = 0;
    const ask = () => {
      const mine = ++asked;
      void shell.media(id, part).then((result) => {
        if (!alive || mine !== asked) return;
        if (result.ok) setState({ phase: 'ready', media: result.value });
        else setState((now) => (now.phase === 'ready' ? now : result.reason === 'offline' ? { phase: 'offline' } : { phase: 'failed', message: result.message }));
      });
    };
    ask();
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
  }, [shell, id, part]);
  return state;
}
