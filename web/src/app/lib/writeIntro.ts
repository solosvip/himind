// 「更多 → 生成中文介绍」（GitHub这条线第 08 张，一个 GitHub 项目才有）：给这一个写一份，排在最前面；已经有介绍的重新写，写好在详情里摆出新旧两份，选了才换。
// 右下角提示条说在写了；没选模型的，提示条上能去设置选。
import type { Item, WindowShell } from '../../bridge';
import { showToast } from '../../parts';

export async function writeIntro(shell: WindowShell, item: Item, pickModel: () => void): Promise<void> {
  if (await askIntro(shell, item, pickModel)) showToast('正在生成中文介绍，完成后显示在详情中');
}

/** 详情里那颗「生成」「重试」也走这里：排上了那一处自己会写「正在生成」，只有没排上才出提示条 */
export async function askIntro(shell: WindowShell, item: Item, pickModel: () => void): Promise<boolean> {
  const result = await shell.intros.write(item.id);
  if (result.ok) return true;
  if (result.reason === 'unset') showToast('未选择生成中文介绍的模型', { icon: 'alert', actions: [{ label: '选择模型', onClick: pickModel }] });
  else showToast(result.reason === 'offline' ? '无法连接后台，未能生成中文介绍' : result.message, { icon: 'alert' });
  return false;
}
