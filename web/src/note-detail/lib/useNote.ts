// 打开一条图文时向后台要它全部的图、正文和存下的评论（第 32 张工单）：打开就要；后台说这一条变了、后台重新连上时再要一次。
// 要到之前、没要到时照卡片先画（标题、第一张图）。
import { useEffect, useState } from 'react';
import type { Note, Shell } from '../../bridge';

export type NoteState = { phase: 'loading' } | { phase: 'ready'; note: Note } | { phase: 'offline' } | { phase: 'failed'; message: string };

export function useNote(shell: Shell, id: number): NoteState {
  const [state, setState] = useState<NoteState>({ phase: 'loading' });
  useEffect(() => {
    let alive = true;
    // 后到的那次回话才算数
    let asked = 0;
    const ask = () => {
      const mine = ++asked;
      void shell.note(id).then((result) => {
        if (!alive || mine !== asked) return;
        if (result.ok) setState({ phase: 'ready', note: result.value });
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
  }, [shell, id]);
  return state;
}
