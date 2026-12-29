// 没翻成时右下角说什么：推文的正文和评论、视频的文字稿、提示词都走这里，说的一样。
// 没给「外文翻译」选模型（unset）的带「打开设置」；别的说「翻译失败：…」。half：翻到一半停下的，翻好的还在。
import type { Result } from '../../bridge';
import { showToast } from '../../parts';

export function showTranslateRefused({ reason, message }: Extract<Result<unknown>, { ok: false }>, onSettings?: () => void, half = false): void {
  if (reason === 'unset') return void showToast(message, { icon: 'alert', actions: onSettings ? [{ label: '打开设置', onClick: onSettings }] : [] });
  const why = reason === 'offline' ? '无法连接后台' : message;
  showToast(half ? `翻译中断：${why}。已翻译的部分已保留` : `翻译失败：${why}`, { icon: 'alert' });
}
