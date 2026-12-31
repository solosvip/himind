// 设置「本地处理」那张进度卡怎么写（待定第 63 张，后台的 LocalModelAPI.Queue）：
// 都处理完了写「全部处理完成」、「立即开始」灰着点不了；剩下的写还剩几条、约多久（后台还没量过一条几秒就不写多久）；
// 正在处理（新存的也算）按钮是「暂停」；点了「暂停」、手上那条还没算完，照实说处理完它再停。
// 点了「立即开始」照后台的回话说：真开始了才说开始，拦着电脑睡眠才说电脑不会睡眠。
// 找接口的向量模型算的（待定第 303 张）：点了暂停的写「已暂停」；一时不通、停住了写原因和几点再试，按钮是「重试」。
import type { LocalQueue } from '../../bridge';
import { memoryQueuedText, memoryWaitText } from '../../shared';
import { durationText } from './backfillState';
import { heldText, stoppedText } from './introsState';

/** 条数写「18,240」，和别处的数字一样带千位逗号 */
export const n = (x: number) => x.toLocaleString('en-US');

const left = (queue: LocalQueue) => queue.total - queue.done;

/** 百分之几；还剩着的不写 100%（51,999 / 52,000 四舍五入会写成 100%） */
export function percent(queue: LocalQueue): number {
  if (queue.total === 0) return 100;
  const pct = Math.round((queue.done / queue.total) * 100);
  return left(queue) > 0 ? Math.min(pct, 99) : pct;
}

/** 停住了，要用户管一管（密钥、余额）：那一行写成红字 */
export const isStuck = (queue: LocalQueue) => queue.stopped !== undefined && left(queue) > 0;

/** 大数字下面那一行 */
export function progressText(queue: LocalQueue, at = new Date()): string {
  if (queue.total === 0) return '暂无需要处理的收藏';
  if (left(queue) === 0) return '全部处理完成';
  const time = queue.perItem === null ? '' : `，${durationText(left(queue) * queue.perItem)}`;
  return `${percent(queue)}% · 剩余 ${n(left(queue))} 条${time}${now(queue, at)}`;
}

/** 后面接的这会儿在做什么：排着等内存的写在等谁 */
function now(queue: LocalQueue, at: Date): string {
  if (queue.waitingFor) return ` · ${memoryWaitText(queue.waitingFor)}`;
  if (queue.paused) return ' · 已暂停';
  if (queue.stopped) return ` · ${stoppedText(queue.stopped, queue.until ?? null, at)}`;
  if (queue.held) return ` · ${heldText(queue.held, queue.until ?? null, at)}`;
  if (queue.finishing) return ' · 处理完当前一条后暂停';
  if (!queue.running) return '';
  return queue.awake ? ' · 正在处理，电脑不会睡眠' : ' · 正在处理';
}

/** 右边那颗按钮写什么、能不能点 */
export function runButton(queue: LocalQueue): { label: string; can: boolean } {
  if (queue.running) return { label: '暂停', can: true };
  const resting = !queue.paused && (queue.stopped !== undefined || queue.held !== undefined);
  return { label: resting ? '重试' : '立即开始', can: left(queue) > 0 };
}

/** 点了「立即开始」「暂停」，照后台的回话右下角说什么；没开始、也没做完的不说（页上照实写着） */
export function startedToast(asked: boolean, queue: LocalQueue | null): { text: string; info?: boolean } | null {
  if (!queue) return null;
  if (!asked) return { text: queue.finishing ? '处理完当前一条后暂停，下次从此处继续' : '已暂停，下次从此处继续' };
  if (queue.waitingFor) return { text: memoryQueuedText(queue.waitingFor, '建立索引'), info: true };
  if (queue.running) return { text: queue.awake ? '已开始处理，期间电脑不会睡眠，可关闭屏幕' : '已开始处理' };
  return left(queue) === 0 ? { text: '全部处理完成', info: true } : null;
}
