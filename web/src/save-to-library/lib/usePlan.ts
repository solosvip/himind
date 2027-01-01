// 小窗打开以后问后台：这一条拆过哪几样、现在开不开得了始。换了一条、关了小窗，晚到的回话不要；turn 变了（点了「重试」）重新问一回。
import { useEffect, useState } from 'react';
import type { ExtractPlan, WindowShell } from '../../bridge';
import type { Resplit } from './saveStore';

export interface Planned {
  plan: ExtractPlan | null;
  /** 问不到时的话 */
  error: string | null;
}

const NOTHING: Planned = { plan: null, error: null };

/** asking 每开一回是新的一份 */
export function usePlan(shell: WindowShell, asking: Resplit | null, turn = 0): Planned {
  const [held, setHeld] = useState<Planned & { asking: Resplit | null }>({ ...NOTHING, asking: null });
  useEffect(() => {
    if (!asking) return;
    let alive = true;
    void shell.extract.plan(asking.key, asking.direction).then((reply) => {
      if (alive) setHeld({ asking, ...(reply.ok ? { plan: reply.value, error: null } : { plan: null, error: reply.message }) });
    });
    return () => {
      alive = false;
    };
  }, [shell, asking, turn]);
  // 这一回的还没回来：不拿上一回的顶；关上去的那几帧（asking 是空的）照原来的画
  return !asking || held.asking === asking ? held : NOTHING;
}
