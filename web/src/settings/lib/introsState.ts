// 设置「功能分配」里「GitHub 项目介绍」下面那几行写什么（GitHub这条线第 08 张，IntroRows 用）：写到哪了、为什么停着、几个没写成、几个还没有介绍。
// 只算字，不碰页面，好单独测。补写以前存的要花钱：先说有几个、大概多少钱，点了才写。
import type { IntrosAction, ProjectIntros } from '../../bridge';
import type { MarkState } from '../../parts';
import { countText, nextTimeText } from '../../shared';

export interface IntroLine {
  key: 'now' | 'failed' | 'missing';
  label: string;
  desc: string;
  tone?: 'error';
  mark: MarkState;
  action: IntrosAction | null;
}

export const INTRO_ACTIONS: Record<IntrosAction, string> = { fill: '全部生成', stop: '停止', retry: '重试' };

/** 写一个大概多少钱（元）：一万一千多字进、七百字出，照 Gemini 3.5 Flash-Lite 的官方价（2026-12-23 查：输入 0.30、输出 2.50 美元 / 百万）约 0.005 美元 */
const YUAN = 0.035;

/** 大概花这么多（元）；subscribed：选的是本机 AI 工具、ChatGPT，用的是订阅里的额度 */
export function feeText(yuan: number, subscribed: boolean): string {
  if (subscribed) return '使用订阅中的额度，不另行收费';
  return `接口费用${yuan < 1 ? '不到 1 元' : `约 ${Math.round(yuan)} 元`}，按低价模型估算，以实际账单为准`;
}

/** 补写这么多个大概花多少 */
export const costText = (count: number, subscribed: boolean) => feeText(count * YUAN, subscribed);

/** 「模型繁忙，稍后自动继续」：知道等到几点的写几点 */
export const heldText = (held: string, until: Date | null, now: Date) =>
  until ? held.replace('稍后自动继续', `${nextTimeText(until, now)} 自动继续`).replace('恢复后自动继续', `${nextTimeText(until, now)} 重试`) : held;

/** 停住了的为什么，后面带上几点自己再试：「余额不足（15:20 自动重试）」 */
export const stoppedText = (why: string, until: Date | null, now: Date) => (until ? `${why}（${nextTimeText(until, now)} 自动重试）` : why);

export function introLines(state: ProjectIntros, subscribed: boolean, now: Date): IntroLine[] {
  const lines: IntroLine[] = [];
  const rest = `还剩 ${countText(state.waiting, ' ')} 个`;
  if (state.waiting && state.stopped) {
    lines.push({ key: 'now', label: `中文介绍已停止生成，${rest}`, desc: stoppedText(state.stopped, state.until, now), tone: 'error', mark: 'failed', action: 'retry' });
  } else if (state.waiting) {
    const action = state.filling ? 'stop' : null;
    lines.push(state.held
      ? { key: 'now', label: `中文介绍等待生成，${rest}`, desc: heldText(state.held, state.until, now), mark: 'attention', action }
      : { key: 'now', label: `正在生成中文介绍，${rest}`, desc: '逐个生成，期间可正常使用', mark: 'busy', action });
  }
  if (state.failed && !(state.waiting && state.stopped)) {
    lines.push({ key: 'failed', label: `${countText(state.failed, ' ')} 个项目未能生成中文介绍`, desc: '点开项目可查看原因', mark: 'attention', action: 'retry' });
  }
  if (state.missing) {
    lines.push({
      key: 'missing', label: `${countText(state.missing, ' ')} 个项目没有中文介绍`, desc: costText(state.missing, subscribed), mark: 'idle', action: 'fill',
    });
  }
  return lines;
}
