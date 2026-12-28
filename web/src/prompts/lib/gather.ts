// 「整理提示词」（提示词第 01 张；右键、行上和详情的「更多」是同一份菜单）：叫后台把收藏里能直接复制的提示词找出来、单独存好，整理完右下角说一声。
// 几条一起的先问一句：每条都要发给模型、下载图片和视频，不小心全选了会花不少钱。没选模型的，提示条上能去设置选。
// 在收藏上点的（gatherPrompts），移到废纸篓的提示词也拿回来；在提示词上点「重新整理」的（gatherAgain）不拿。
import type { Item, Result, WindowShell } from '../../bridge';
import { askConfirm, showToast } from '../../parts';
import { countText } from '../../shared';
import { follow } from './follow';
import { viewPrompts } from './viewPrompts';

/** 能整理的：GitHub 的项目不整理（一个合集几百条，会把那一页占满），废纸篓里的也不 */
export const canGather = (item: Item): boolean => item.source !== 'github' && !item.trashed;

type Refused = Extract<Result<unknown>, { ok: false }>;

export async function gatherPrompts(shell: WindowShell, items: readonly Item[], pickModel: () => void): Promise<void> {
  const picked = items.filter(canGather), many = picked.length > 1;
  if (!picked.length) return;
  if (many && !(await agreed(shell, picked.length, pickModel))) return;
  const started: number[] = [];
  let refused: Refused | null = null;
  for (const { id } of picked) {
    const reply = await shell.prompts.gather(id, true);
    if (reply.ok) started.push(id);
    else refused = reply;
    // 没选模型、后台没开：后面的也一样
    if (!reply.ok && (reply.reason === 'unset' || reply.reason === 'offline')) break;
  }
  if (!started.length) return refused ? refuse(refused, pickModel) : undefined;
  const skipped = picked.length - started.length;
  const now = many ? `正在整理 ${countText(started.length, ' ')} 条收藏中的提示词` : '正在整理提示词';
  showToast(`${now}，完成后显示在「提示词」中${skipped ? `；${countText(skipped, ' ')} 条已跳过` : ''}`, { icon: 'prompt' });
  follow(shell, started, (made) => void viewPrompts(shell, made));
}

/** 从一条提示词把它原来那条收藏重新整理一遍 */
export async function gatherAgain(shell: WindowShell, item: number, pickModel: () => void): Promise<void> {
  const reply = await shell.prompts.gather(item);
  if (!reply.ok) return refuse(reply, pickModel);
  showToast('正在重新整理提示词', { icon: 'prompt' });
  follow(shell, [item], (made) => void viewPrompts(shell, made));
}

/** 几条一起的先问：发给谁、每条会做什么 */
async function agreed(shell: WindowShell, count: number, pickModel: () => void): Promise<boolean> {
  const known = await shell.ai.list();
  if (!known.ok) return refuse(known, pickModel), false;
  const { models, local, uses } = known.value, chosen = uses.promptGather;
  if (!chosen) return refuse({ ok: false, reason: 'unset', message: '' }, pickModel), false;
  const name = [...models, ...local].find((one) => one.id === chosen)?.name ?? 'ChatGPT';
  return askConfirm({
    title: `整理 ${countText(count, ' ')} 条收藏中的提示词？`,
    facts: [['使用模型', name]],
    detail: '每条收藏的正文、图片中的文字和视频文字稿都会发送给该模型，图片和视频会下载到本机。',
    confirmLabel: '开始整理',
    tone: 'choice',
  });
}

function refuse(result: Refused, pickModel: () => void): void {
  if (result.reason === 'unset') return void showToast('未选择整理提示词的模型', { icon: 'alert', actions: [{ label: '选择模型', onClick: pickModel }] });
  showToast(result.reason === 'offline' ? '无法连接后台，未能整理提示词' : `未能整理提示词：${result.message}`, { icon: 'alert' });
}
