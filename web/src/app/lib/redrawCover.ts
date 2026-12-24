// 点开一个 GitHub 项目，封面上的「重做封面」「重试」「关闭」（GitHub这条线第 09 张）：点一次画一张、花一张的钱，画好自己换上。
// 画到哪了写在封面上（project-detail）和侧栏底部（useCoverJob），这里只在没排上时出提示条；还没有画图的模型的，提示条上能去设置里加、去选。
import type { Item, Redraw, Result, WindowShell } from '../../bridge';
import { createStore, showToast } from '../../parts';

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
  if (result.reason !== 'unset') {
    refused(result, '未能重做封面');
    return null;
  }
  // 一个画图的模型都没加过的去「模型」里加；加过、没选给它的去「AI 功能」里选
  const known = await shell.ai.list();
  const some = known.ok && known.value.models.some((one) => one.image);
  showToast(some ? '未给「重做封面」选择模型' : '重做封面需要先添加图片生成模型', {
    icon: 'alert',
    actions: [some ? { label: '选择模型', onClick: () => openTab('AI 功能') } : { label: '添加模型', onClick: () => openTab('模型') }],
  });
  return null;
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
