// 设置「GitHub」的「重新整理」写什么（GitHub这条线第 16 张，ReworkGroup 用）：能整理几个、大概多少钱，整理到哪了、停着是为什么、能做什么。
// 只算字，不碰页面，好单独测。
import { REWORK_SAMPLES, type ReworkMode, type ReworkRun } from '../../bridge';
import type { MarkState } from '../../parts';
import { countText } from '../../shared';
import { feeText, heldText } from './introsState';

/** 整理一个大概多少钱（元）：重写和新写一样；只重挑标签不发说明书，两千来字进、几十个字出，约是重写的七分之一 */
const YUAN: Record<ReworkMode, number> = { all: 0.035, tags: 0.005 };

export const MODE_NAMES: Record<ReworkMode, string> = { all: '重新生成介绍和标签', tags: '仅重新选择标签' };

/** 整理这么多个大概花多少 */
export const reworkFee = (mode: ReworkMode, count: number, subscribed: boolean) => feeText(count * YUAN[mode], subscribed);

/** 还没开始的那一行：先整理几个、全部整理完大概多少钱 */
export function planText(mode: ReworkMode, count: number, subscribed: boolean): string {
  if (!count) return mode === 'all' ? '没有已生成中文介绍的项目' : '没有可重新选择标签的项目';
  const first = count > REWORK_SAMPLES ? `先整理 ${REWORK_SAMPLES} 个样本供查看，共 ${countText(count, ' ')} 个项目` : `共 ${countText(count, ' ')} 个项目，整理后可先查看再替换`;
  return `${mode === 'tags' ? '介绍保持不变，' : ''}${first}；${reworkFee(mode, count, subscribed)}`;
}

/** view 打开样本；finish 收起来（样本没换上的就是不要了） */
export type ReworkButton = 'view' | 'pause' | 'proceed' | 'finish';

export interface ReworkLine {
  label: string;
  desc: string;
  tone?: 'error';
  mark: MarkState;
  /** 进度圈到几（0～100） */
  progress: number;
  /** 从左到右；最后一颗是最该点的 */
  buttons: { act: ReworkButton; name: string }[];
}

/** 样本里整理好了几个、等着看 */
export const readyCount = ({ target, failed }: ReworkRun) => target - failed.length;

export function reworkLine(run: ReworkRun, now: Date): ReworkLine {
  const { phase, done, target, failed } = run;
  const at = `${countText(done, ' ')}/${countText(target, ' ')}`, progress = target ? (done / target) * 100 : 0;
  const pause = { act: 'pause', name: '暂停' } as const;
  if (phase === 'paused') {
    const buttons = [{ act: 'finish', name: '结束' }, { act: 'proceed', name: '继续' }] as const;
    const label = `重新整理已暂停，已完成 ${at}`;
    return run.problem
      ? { label, desc: run.problem, tone: 'error', mark: 'failed', progress, buttons: [...buttons] }
      : { label, desc: '可随时继续，已整理的不会重复整理', mark: 'attention', progress, buttons: [...buttons] };
  }
  if (phase === 'sampled') {
    const ready = readyCount(run);
    return ready > 0
      ? { label: `${countText(ready, ' ')} 个样本已整理完成`, desc: '项目尚未更改，查看后再决定是否替换', mark: 'attention', progress: 100, buttons: [{ act: 'view', name: '查看样本' }] }
      : { label: '样本均未能整理', desc: '项目保持原有内容', mark: 'attention', progress: 100, buttons: [{ act: 'finish', name: '结束' }] };
  }
  if (phase === 'done') {
    const put = target - failed.length;
    if (!put) return { label: '项目均未能整理', desc: '项目保持原有内容', mark: 'attention', progress: 100, buttons: [{ act: 'finish', name: '结束' }] };
    const label = `已重新整理 ${countText(put, ' ')} 个项目`;
    return { label, desc: '新的内容已替换到项目中', mark: 'done', progress: 100, buttons: [{ act: 'finish', name: '完成' }] };
  }
  if (run.held) return { label: `重新整理等待继续，已完成 ${at}`, desc: heldText(run.held, run.until, now), mark: 'attention', progress, buttons: [pause] };
  return phase === 'sampling'
    ? { label: `正在整理样本 ${at}`, desc: '完成后可对比新旧内容，确认前不会更改项目', mark: 'progress', progress, buttons: [pause] }
    : { label: `正在重新整理 ${at}`, desc: '逐个整理并替换，期间可正常使用', mark: 'progress', progress, buttons: [pause] };
}
