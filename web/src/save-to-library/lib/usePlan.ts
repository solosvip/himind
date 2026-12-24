// 小窗打开以后问后台勾哪几样：先拿默认的，快速决策还在想就接着等一回；换了要存的收藏、关了小窗，晚到的回话不要。
import { useEffect, useState } from 'react';
import type { ExtractPlan, WindowShell } from '../../bridge';

/** 还在想时最多再问几回（后台每回最多等二十秒） */
const ASKS = 3;

export interface Planned {
  plan: ExtractPlan | null;
  /** 问不到时的话 */
  error: string | null;
}

export function usePlan(shell: WindowShell, keys: readonly string[] | null): Planned {
  const [planned, setPlanned] = useState<Planned>({ plan: null, error: null });
  const wanted = keys?.join('\n') ?? null;
  useEffect(() => {
    if (wanted === null) return;
    const asking = wanted.split('\n');
    let alive = true;
    setPlanned({ plan: null, error: null });
    const ask = async () => {
      let reply = await shell.extract.plan(asking);
      for (let again = 0; alive && reply.ok && reply.value.thinking && again < ASKS; again++) {
        setPlanned({ plan: reply.value, error: null });
        reply = await shell.extract.plan(asking, true);
      }
      if (!alive) return;
      // 想了几回还没回来：就照默认勾的，不再说「正在挑选」
      if (reply.ok) setPlanned({ plan: { ...reply.value, thinking: false }, error: null });
      else setPlanned((now) => (now.plan ? { plan: { ...now.plan, thinking: false }, error: null } : { plan: null, error: reply.message }));
    };
    void ask();
    return () => {
      alive = false;
    };
  }, [shell, wanted]);
  return planned;
}
