// 没轮到的几件一起停（等着拆的、拆完等着归入知识树的）：后台一回停一件，从排在最后的往前停（从前往后停的话，停着停着前面的又轮到了）。
// 只有顺序和记账。
import type { ExtractJob } from '../../bridge';
import { isWaiting } from './progress';

/**
 * 一件件停没轮到的；轮到某一件时它已经开始做了，就不动它（正在做的那一行自己有「停止」）。回没停成几件。
 * jobs 每停一件重新要一次最新的进度
 */
export async function stopQueued(jobs: () => readonly ExtractJob[], cancel: (id: string) => Promise<boolean>): Promise<number> {
  let failed = 0;
  for (const id of jobs().filter(isWaiting).map((job) => job.id).reverse()) {
    if (!jobs().some((job) => job.id === id && isWaiting(job))) continue;
    if (!(await cancel(id))) failed++;
  }
  return failed;
}
