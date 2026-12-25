// 改了「下载媒体」以后问的两件事（媒体下载第 02 张，规格用户故事 21～23、36～40；MediaDownloadGroup 存好设置以后叫）：
// 开始下了的（哪些来源的图片、视频）——先问后台要补多少，有要补的才弹「以后再说 / 开始下载」（选择框，蓝的）；开始就叫后台慢慢下。
// 不下了的——先量已经下好的占多少，有才弹「保留 / 删除并释放 …」（灰字写明删除后改回原网址；做了回不去，红的；默认保留，焦点在「保留」上）；
// 这几样里有单独下载的（自己点「下载」存的），按钮上面多一个「同时删除单独下载的 N 个（多大）」，默认不勾、单独下载的留着；
// 勾上了按钮上的字连它们算上，叫后台一起删（下载与导出第 05 张）。只有单独下载的、没有自动下好的，不弹（默认就是留着）；
// 原地址几天就失效的来源（Instagram）去掉勾以前另问一句（confirmStop，Instagram这条线第 04 张）：存设置以前问，说清以后会怎样，取消就什么都不变。
// 删掉以后右下角说腾出了多少，「已用空间」重新数。问不到、没做成的右下角说为什么，设置照样存着。
import type { Backfill, MediaChoice, Result, WindowShell } from '../../bridge';
import { askTools } from '../../media-files';
import { askConfirm, askConfirmChecked, showToast } from '../../parts';
import { sourceById } from '../../sources';
import { isEmptyPlan, planQuestion, removeQuestion, singlesCheck } from './backfillState';
import { kindsText, stopQuestion, type MediaKind } from './mediaDownload';
import { sizeText } from '../../shared';

export interface BackfillPromptContext {
  shell: WindowShell;
  /** 补下载那一行换上后台回的新样子 */
  started(state: Backfill): void;
  /** 删掉了：「已用空间」重新数 */
  freed(): void;
}

/** 这几样是哪几个来源的：「X」「X、小红书」 */
const names = ({ images, videos }: MediaChoice) => [...new Set([...images, ...videos])].map((id) => sourceById(id)?.name ?? id).join('、');

const failed = (what: string, result: Extract<Result<unknown>, { ok: false }>) =>
  showToast(result.reason === 'offline' ? `无法连接后台，${what}` : `${what}：${result.message}`, { icon: 'alert' });

/** 叫后台开始补；里面有哔哩哔哩的视频、下载工具还没下过的先问一句（哔哩哔哩这条线第 06 张），不下就不开始（回 null） */
export async function startBackfill(shell: WindowShell, choice: MediaChoice): Promise<Result<Backfill> | null> {
  const result = await shell.backfill.start(choice);
  if (result.ok || result.reason !== 'tools') return result;
  return (await askTools(result.message, '下载')) ? shell.backfill.start(choice, true) : null;
}

/** 原地址几天就失效的来源去掉一样的勾：答应了才去掉；焦点在「取消」上 */
export const confirmStop = (id: string, kind: MediaKind) =>
  askConfirm({ ...stopQuestion(names({ images: [id], videos: [] }), kind), confirmLabel: '停止下载', tone: 'choice', initial: 'no' });

/** 开始下了的这几样：以前没下的补不补 */
export async function offerBackfill({ shell, started }: BackfillPromptContext, choice: MediaChoice) {
  const plan = await shell.backfill.plan(choice);
  if (!plan.ok) return failed('无法获取未保存的数量', plan);
  if (isEmptyPlan(plan.value)) return;
  const question = planQuestion(plan.value, names(choice), kindsText(choice));
  if (!(await askConfirm({ ...question, confirmLabel: '开始下载', cancelLabel: '以后再说', tone: 'choice' }))) return;
  const result = await startBackfill(shell, choice);
  if (!result) return;
  if (!result.ok) return failed('补下载未开始', result);
  started(result.value);
}

/** 不下了的这几样：已经下好的留着还是删掉 */
export async function offerRemove({ shell, freed }: BackfillPromptContext, choice: MediaChoice) {
  const local = await shell.backfill.local(choice);
  if (!local.ok) return failed('无法获取已下载的大小', local);
  if (local.value.files === 0) return;
  const question = removeQuestion(local.value, names(choice), kindsText(choice));
  const check = singlesCheck(local.value);
  const answer = await askConfirmChecked({ ...question, cancelLabel: '保留', initial: 'no', ...(check && { check }) });
  if (!answer.yes) return;
  const result = await shell.backfill.remove(choice, answer.checked);
  if (!result.ok) return failed('删除失败', result);
  showToast(`已删除，释放 ${sizeText(result.value.bytes)}`, { icon: 'check' });
  freed();
}
