// 「找一遍」正等着接口缓过来时，那一块进度条下面那一句（快速决策和技能第 18 张；2026-12-15 用户：到了限制解除自动续上，
// 这时要有一个提示，稍后会自动重试）。后台写着等到几点、为什么（FindWaiting），这里说成人话，不带接口的原话。
// 密钥、余额不行的写为什么、几点自己再试（和自动翻译那几样停住时一个写法）。
// 太频繁要等十分钟以上的，多半是一天的额度用完了：写几点接着找（「16:30」「明天 8:00」），别的写「稍后」。
import type { FindWaiting } from '../../bridge';
import { nextTimeText } from '../../shared';

/** 等到几点要写出来：比这久的 */
const LONG_MS = 10 * 60 * 1000;

export function waitingText(waiting: FindWaiting, now: Date): string {
  if (waiting.why === 'refused') return `${waiting.problem ?? '所选模型的接口拒绝了请求'}（${nextTimeText(waiting.until, now)} 自动重试）`;
  if (waiting.why === 'server') return '所选模型的服务暂时出错，稍后自动继续';
  if (waiting.why === 'offline') return '暂时连不上所选模型，稍后自动继续';
  if (waiting.until.getTime() - now.getTime() > LONG_MS) return `所选模型的额度暂时用完了，${nextTimeText(waiting.until, now)} 自动继续`;
  return '请求太频繁，稍后自动继续';
}
