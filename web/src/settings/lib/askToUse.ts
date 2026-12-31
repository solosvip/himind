// 给功能选模型以前先问的那一句：选给自动归类、每日检查，还没同意过把内容发给它的才问（两样发的不一样，各问各的）。设置里选、在别的页上当场选都走这里。
import type { AIFeature, AIModels, AIUseOptions } from '../../bridge';
import { askConfirm } from '../../parts';
import { agreement, checkAgreement } from './decision';

/** 回要不要带上「同意了」；用户不允许是 null，什么都不改 */
export async function askToUse(ai: AIModels, feature: AIFeature, id: string | null): Promise<Pick<AIUseOptions, 'agree'> | null> {
  const [asks, said] = feature === 'dailyCheck' ? [ai.toAgreeChecks, checkAgreement] : [feature === 'quickDecide' ? ai.toAgree : [], agreement];
  if (id === null || !asks.includes(id)) return { agree: false };
  return (await askConfirm(said(ai, id))) ? { agree: true } : null;
}
