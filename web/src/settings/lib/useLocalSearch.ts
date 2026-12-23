// 打开设置「模型」时找一遍本机 AI 工具（本机 AI 工具第 03 张）：先发一次快找，
// 后台在找的时候隔一会儿读一次名单，找完名单里就是新的。
// 点「重新查找」发一次深找（找得更深：登录 shell、各个 Node 版本……）。后台没开时不找。
import { useCallback, useEffect, useRef } from 'react';
import type { AIModels, WindowShell } from '../../bridge';
import { showToast } from '../../parts';

/** 在找的时候隔多久读一次名单 */
const POLL = 700;

export function useLocalSearch({ shell, ai, online, set }: {
  shell: WindowShell;
  ai: AIModels | undefined;
  online: boolean | null;
  set(value: AIModels): void;
}) {
  const started = useRef(false);
  const find = useCallback(
    async (deep: boolean) => {
      const result = await shell.ai.findLocal(deep);
      if (result.ok) set(result.value);
      else if (deep) showToast(result.reason === 'offline' ? '无法连接后台，未能查找' : `查找失败：${result.message}`, { icon: 'alert' });
    },
    [shell, set],
  );
  useEffect(() => {
    if (started.current || online === false) return;
    started.current = true;
    void find(false);
  }, [online, find]);
  const searching = ai?.searching === true;
  useEffect(() => {
    if (!searching) return;
    const timer = setInterval(async () => {
      const result = await shell.ai.list();
      if (result.ok) set(result.value);
    }, POLL);
    return () => clearInterval(timer);
  }, [searching, shell, set]);
  return { findDeep: () => void find(true) };
}
