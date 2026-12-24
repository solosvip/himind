// 小窗打开以后问后台勾哪几样：先拿默认的，快速决策还在想就接着等一回；换了要存的收藏、关了小窗，晚到的回话不要。
// turn 变了（点了「重试」）重新问一回。
import { useEffect, useState } from 'react';
import type { ExtractPlan, WindowShell } from '../../bridge';
import { keyOf, type Savable } from './saveStore';

/** 还在想时最多再问几回（后台每回最多等二十秒） */
const ASKS = 3;

export interface Planned {
  plan: ExtractPlan | null;
  /** 问不到时的话 */
  error: string | null;
}

const NOTHING: Planned = { plan: null, error: null };

/** items 是这一回打开小窗要存的那几条（每开一回是新的一份） */
export function usePlan(shell: WindowShell, items: readonly Savable[] | null, turn = 0): Planned {
  const [held, setHeld] = useState<Planned & { items: readonly Savable[] | null }>({ ...NOTHING, items: null });
  useEffect(() => {
    if (!items) return;
    const asking = items.map((item) => keyOf(item)!);
    let alive = true;
    const set = (next: Planned) => setHeld({ ...next, items });
    const ask = async () => {
      let reply = await shell.extract.plan(asking);
      let latest: ExtractPlan | null = null;
      for (let again = 0; alive && reply.ok && reply.value.thinking && again < ASKS; again++) {
        latest = reply.value;
        set({ plan: latest, error: null });
        reply = await shell.extract.plan(asking, true);
      }
      if (!alive) return;
      // 想了几回还没回来：就照默认勾的，不再说「正在挑选」
      if (reply.ok) set({ plan: { ...reply.value, thinking: false }, error: null });
      else set(latest ? { plan: { ...latest, thinking: false }, error: null } : { plan: null, error: reply.message });
    };
    void ask();
    return () => {
      alive = false;
    };
  }, [shell, items, turn]);
  // 这一回的还没回来：不拿上一回的顶；关上去的那几帧（items 是空的）照原来的画
  return !items || held.items === items ? held : NOTHING;
}
