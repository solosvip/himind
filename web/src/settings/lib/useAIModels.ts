// 设置里「AI 功能」「模型」两页共用的一份（界面整理第 07 张把原来的「AI 模型」页拆成两页）：接了哪些模型、每样功能选用哪个，
// 给功能选用哪个（选给快速决策、还没同意过发给它的先问一句）。打开哪一页都快找一遍本机 AI 工具（useLocalSearch）。
import type { AIFeature, AIUseOptions, WindowShell } from '../../bridge';
import { askConfirm, showToast } from '../../parts';
import { agreement } from './decision';
import { nameOf } from './localTools';
import { useLocalSearch } from './useLocalSearch';
import { useRemote, valueOf } from './useRemote';

export function useAIModels(shell: WindowShell, online: boolean | null) {
  const { remote, set } = useRemote('AI 模型', () => shell.ai.list(), { online });
  const ai = valueOf(remote);
  const { findDeep } = useLocalSearch({ shell, ai, online, set });

  const failed = (message: string, offline: boolean) => showToast(offline ? '无法连接后台，未能修改' : `修改失败：${message}`, { icon: 'alert' });

  /** 给功能选用哪个。选给快速决策、还没同意过发给它的先问一句，不允许就还是原来的；回选上了没有 */
  const use = async (feature: AIFeature, id: string | null, options: Omit<AIUseOptions, 'agree'> = {}, models = ai): Promise<boolean> => {
    const ask = feature === 'quickDecide' && id !== null && models?.toAgree.includes(id) ? agreement(models, id) : null;
    if (ask && !(await askConfirm(ask))) return false;
    const result = await shell.ai.use(feature, id, { ...options, agree: ask !== null });
    if (!result.ok) {
      failed(result.message, result.reason === 'offline');
      return false;
    }
    set(result.value);
    return true;
  };
  /** 这样功能用的模型叫什么（「视频转文字」的说明要写，待定第 29 张）；没分是 null */
  const usedName = (feature: 'tidyTranscript' | 'translate') => (ai ? nameOf(ai, ai.uses[feature]) : null);

  return {
    ai, set, use, usedName, failed, findDeep,
    /** 还没读到、后台没开：点不了 */
    off: online === false || ai === undefined,
    waiting: remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取',
  };
}
