// 「更多 → 转写」（视频转文字第 04 张，列表多选、右键、详情工具栏的「更多」都是 itemMenu 这一份）：叫后台把这几条里还没转好的视频都排上
// （第一条、推文串、评论里的都算），右下角提示条说排上几个、跳过几个转过了的；服务没设好时提示条带「去设置」，和详情里点「转写」一样。
// 里面有没下到本机的哔哩哔哩视频、下载工具还没下过的，和详情里一样先问一句（哔哩哔哩这条线第 08 张），取消就当没点。
// 转到哪了不在这里看：排上的每个视频在详情里各自写着。
// 本机模型因为内存不够、要等另一个本地模型做完的（本地模型统一管理第 03 张），提示条照实说谁在跑、它做完就接着做。
import type { Item, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { memoryQueuedText } from '../../shared';
import { askSpeechTools, showTranscribeRefused } from '../../transcript';

/** 提示条说什么：picked 是选了几条，queued 是排上的视频个数，skipped 是转过、跳过的；waitingFor 是因为内存不够在等谁做完 */
export function queuedText(picked: number, queued: number, skipped: number, waitingFor?: string): string {
  const these = picked > 1 ? '所选内容' : '此内容';
  if (queued === 0) return skipped > 0 ? `${these}中的视频均已转写` : `${these}中没有可转写的视频`;
  if (waitingFor) return memoryQueuedText(waitingFor, `${queued} 个视频转写`) + (skipped > 0 ? `；${skipped} 个此前已完成，已跳过` : '');
  return skipped > 0 ? `已将 ${queued} 个视频加入转写队列；${skipped} 个此前已完成，已跳过` : `已将 ${queued} 个视频加入转写队列，完成后可在详情中查看`;
}

export async function transcribeItems(shell: Shell, items: readonly Item[], onSettings: () => void): Promise<void> {
  if (!items.length) return;
  const ids = items.map((item) => item.id);
  let result = await shell.transcribe.startMany(ids);
  if (!result.ok && result.reason === 'tools') {
    if (!(await askSpeechTools(result.message))) return;
    result = await shell.transcribe.startMany(ids, true);
  }
  if (!result.ok) return showTranscribeRefused(result, onSettings);
  const { queued, skipped, waitingFor } = result.value;
  showToast(queuedText(items.length, queued, skipped, waitingFor), { icon: queued > 0 && !waitingFor ? 'video' : 'info' });
}
