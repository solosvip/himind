// 窗口里画不画提示词（规格「工单」：九张全做完才放出来，在那以前正式版里一样都没有）。后台说了算：一扇窗口问到一回就记着，没连上的下回再问。
import { useEffect, useState } from 'react';
import type { PromptsApi, WindowShell } from '../../bridge';

const known = new WeakMap<PromptsApi, boolean>();

export async function promptsShown({ prompts }: Pick<WindowShell, 'prompts'>): Promise<boolean> {
  const before = known.get(prompts);
  if (before !== undefined) return before;
  const said = await prompts.shown();
  if (said !== null) known.set(prompts, said);
  return said ?? false;
}

export function usePromptsShown(shell: Pick<WindowShell, 'prompts' | 'subscribe'>): boolean {
  const [shown, setShown] = useState(() => known.get(shell.prompts) ?? false);
  useEffect(() => {
    let live = true;
    const ask = () => void promptsShown(shell).then((yes) => live && setShown(yes));
    ask();
    const off = shell.subscribe((event) => {
      if (event.type === 'agent' && event.online) ask();
    });
    return () => {
      live = false;
      off();
    };
  }, [shell]);
  return shown;
}
