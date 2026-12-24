// 一次存了几条的那一批：做完一件记一件，全做完了交出来说一句（不一条弹一回）。只记账。
import type { ExtractJob } from '../../bridge';
import { isRunning } from './progress';

interface Batch {
  ids: readonly string[];
  over: Map<string, ExtractJob>;
  /** 进度里见过它没有：见过以后再找不着的，是做完了被后面的挤出名单了 */
  seen: boolean;
}

export function createBatches() {
  let all: Batch[] = [];
  return {
    /** 只有一条的不成批。后来又存了同一件的，归新的那一批 */
    add(ids: readonly string[]) {
      const fresh = new Set(ids);
      all = all.map((batch) => ({ ...batch, ids: batch.ids.filter((id) => !fresh.has(id)) })).filter((batch) => batch.ids.length);
      if (ids.length > 1) all.push({ ids, over: new Map(), seen: false });
    },
    has: (id: string) => all.some((batch) => batch.ids.includes(id)),
    /** 照这一回的进度记账；齐了的那几批交出来（做完、没拆成、停下的那几件），以后不再记 */
    settle(jobs: readonly ExtractJob[]): ExtractJob[][] {
      const now = new Map(jobs.map((job) => [job.id, job]));
      const full: ExtractJob[][] = [];
      all = all.filter((batch) => {
        let waiting = 0;
        for (const id of batch.ids) {
          const job = now.get(id);
          if (job) batch.seen = true;
          if (job && !isRunning(job)) batch.over.set(id, job);
          else if (job) batch.over.delete(id);
        }
        for (const id of batch.ids) if (!batch.over.has(id) && (now.has(id) || !batch.seen)) waiting++;
        if (!waiting) full.push(batch.ids.flatMap((id) => batch.over.get(id) ?? []));
        return waiting > 0;
      });
      return full;
    },
  };
}
