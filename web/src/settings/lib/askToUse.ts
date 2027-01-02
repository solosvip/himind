// 给功能选模型以前先问的那一句：选给自动归类、每日检查、识别图片文字、语义搜索，还没同意过把内容发给它的才问（几样发的不一样，各问各的）。设置里选、在别的页上当场选都走这里。
import type { AIFeature, AIModels, AIUseOptions } from '../../bridge';
import { askConfirm, type ConfirmOptions } from '../../parts';
import { agreement, checkAgreement, pictureAgreement, vectorAgreement } from './decision';

type Ask = { asks(ai: AIModels): string[]; said(ai: AIModels, id: string): ConfirmOptions };
const ASKS: Partial<Record<AIFeature, Ask>> = {
  quickDecide: { asks: (ai) => ai.toAgree, said: agreement },
  dailyCheck: { asks: (ai) => ai.toAgreeChecks, said: checkAgreement },
  readPictures: { asks: (ai) => ai.toAgreePictures, said: pictureAgreement },
  semanticSearch: { asks: (ai) => ai.toAgreeVectors, said: vectorAgreement },
};

/** 回要不要带上「同意了」；用户不允许是 null，什么都不改 */
export async function askToUse(ai: AIModels, feature: AIFeature, id: string | null): Promise<Pick<AIUseOptions, 'agree'> | null> {
  const one = ASKS[feature];
  if (!one || id === null || !one.asks(ai).includes(id)) return { agree: false };
  return (await askConfirm(one.said(ai, id))) ? { agree: true } : null;
}
