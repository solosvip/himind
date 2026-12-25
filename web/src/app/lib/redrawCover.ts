// 点开一个 GitHub 项目，封面上的「重做封面」「重试」「关闭」（GitHub这条线第 09 张）：点一次画一张、花一张的钱，画好自己换上。
// 右键菜单、多选工具栏上的「重做封面」（第 18 张）：几个一起，先写清几张、约多少元，确认了才排上。
// 画到哪了写在封面上（project-detail）和侧栏底部（useCoverJob），这里只在没排上时出提示条；还没有画图的模型的，提示条上能去设置里加、去选。
import type { Item, Redraw, Result, WindowShell } from '../../bridge';
import { askConfirm, createStore, showToast } from '../../parts';
import { countText } from '../../shared';
import { asked, coverConfirm } from './coverQuote';

const touched = createStore(0);
const touch = () => touched.set(touched.get() + 1);
/** 排上了、收起来了：侧栏底部那一行马上问一回 */
export const onCoverTouched = touched.subscribe;

const refused = (result: Extract<Result<unknown>, { ok: false }>, what: string) =>
  showToast(result.reason === 'offline' ? `无法连接后台，${what}` : result.message, { icon: 'alert' });

export async function drawCover(shell: WindowShell, item: Item, openTab: (tab: string) => void): Promise<Redraw | null> {
  const result = await shell.covers.draw(item.id);
  if (result.ok) {
    touch();
    return result.value;
  }
  await undrawn(shell, result, openTab);
  return null;
}

/** 几个项目一起重做：先问要花多少，确认了再排上 */
export async function drawCovers(shell: WindowShell, items: readonly Item[], openTab: (tab: string) => void): Promise<void> {
  const ids = items.map((item) => item.id);
  const quote = await shell.covers.drawMany(ids, false);
  if (!quote.ok) return undrawn(shell, quote, openTab);
  if (!asked(quote.value)) return void showToast(quote.value.going ? '封面正在重做' : '所选项目的内容不完整，无法重做封面', { icon: 'image' });
  if (!(await askConfirm(coverConfirm(quote.value, items.length > 1 ? null : items[0]!.lead)))) return;
  const result = await shell.covers.drawMany(ids, true);
  if (!result.ok) return undrawn(shell, result, openTab);
  touch();
  const n = asked(result.value);
  if (n) showToast(n > 1 ? `正在重做 ${countText(n, ' ')} 个封面，完成后自动替换` : '正在重做封面，完成后自动替换');
}

/** 没排上：说为什么；还没有画图的模型的指路 */
async function undrawn(shell: WindowShell, result: Extract<Result<unknown>, { ok: false }>, openTab: (tab: string) => void): Promise<void> {
  if (result.reason !== 'unset') return void refused(result, '未能重做封面');
  // 一个画图的模型都没加过的去「模型」里加；加过、没选给它的去「AI 功能」里选
  const known = await shell.ai.list();
  const some = known.ok && known.value.models.some((one) => one.image);
  showToast(some ? '未给「重做封面」选择模型' : '重做封面需要先添加图片生成模型', {
    icon: 'alert',
    actions: [some ? { label: '选择模型', onClick: () => openTab('AI 功能') } : { label: '添加模型', onClick: () => openTab('模型') }],
  });
}

/** 还没发出去的都不画了 */
export async function cancelCovers(shell: WindowShell): Promise<void> {
  const result = await shell.covers.cancel();
  if (!result.ok) return void refused(result, '操作未完成');
  touch();
}

export async function dismissCover(shell: WindowShell, id: number): Promise<Redraw | null> {
  const result = await shell.covers.dismiss(id);
  if (!result.ok) {
    refused(result, '操作未完成');
    return null;
  }
  touch();
  return result.value;
}
