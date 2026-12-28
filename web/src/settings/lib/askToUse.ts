// 给功能选模型以前先问的那一句：选给自动归类、还没同意过把收藏发给它的才问。设置里选、在别的页上当场选都走这里。
import type { AIFeature, AIModels, AIUseOptions, WindowShell } from '../../bridge';
import { askConfirm } from '../../parts';
import { promptsShown } from '../../prompts';
import { agreement } from './decision';

/** 回要不要带上「同意了」；用户不允许是 null，什么都不改 */
export async function askToUse(
  shell: Pick<WindowShell, 'prompts'>, ai: AIModels, feature: AIFeature, id: string | null,
): Promise<Pick<AIUseOptions, 'agree'> | null> {
  if (feature !== 'quickDecide' || id === null || !ai.toAgree.includes(id)) return { agree: false };
  return (await askConfirm(agreement(ai, id, await promptsShown(shell)))) ? { agree: true } : null;
}
