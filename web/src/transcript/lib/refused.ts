// 没开始转时右下角说什么（视频转文字第 01、04 张）：详情里点「转写」、列表多选「更多 → 转写」都走这里，两处说的一样。
// 服务没设好（unset）：说「先在设置里选用什么转」、带「去设置」；后台没开、别的原因：「没开始转：…」。
// 文字稿没翻成（待定第 29 张，卡片里点「翻译」）：没给「外文翻译」选模型带「去设置」；别的说「翻译失败：…」。
import type { Result } from '../../bridge';
import { showToast } from '../../parts';

export function showTranscribeRefused(result: Extract<Result<unknown>, { ok: false }>, onSettings?: () => void): void {
  if (result.reason === 'unset') return void showToast(result.message, { icon: 'alert', actions: onSettings ? [{ label: '打开设置', onClick: onSettings }] : [] });
  showToast(`转写未开始：${result.reason === 'offline' ? '无法连接后台' : result.message}`, { icon: 'alert' });
}

export function showTranslateRefused(result: Extract<Result<unknown>, { ok: false }>, onSettings?: () => void): void {
  if (result.reason === 'unset') return void showToast(result.message, { icon: 'alert', actions: onSettings ? [{ label: '打开设置', onClick: onSettings }] : [] });
  showToast(`翻译失败：${result.reason === 'offline' ? '无法连接后台' : result.message}`, { icon: 'alert' });
}
