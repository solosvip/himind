// 设置「视频转写」一组里「YouTube 工具」那一行怎么写（YouTube这条线第 08 张）：下好没有、在下到几成、各是哪一版、上回看新版是什么时候；
// 按钮没下过是「下载」、没下成是「重试」、下好了是「检查更新」，在下、在看新版时按不了。说法照 DESIGN.md「十五、界面文字」。
// 点了以后下完、看完时提示条说结果（toolsDone）。
import type { YouTubeToolsStatus } from '../../bridge';
import { agoText } from '../../shared';

export interface ToolsRow {
  desc: string;
  /** 悬停说明：换新版没成的原因（说明里只写「更新失败」） */
  title?: string;
  button: string;
  /** 点按钮做什么；null 是按不了 */
  action: 'download' | 'update' | null;
}

const percent = (progress: number) => `${Math.round(progress * 100)}%`;
const versions = (now: YouTubeToolsStatus) => `yt-dlp ${now.ytdlp ?? '未知'} · Deno ${now.deno ?? '未知'}`;

/** problem：读不到时后台说的原因（上回读到过的照上回的写） */
export function toolsRow(now: YouTubeToolsStatus | undefined, problem: string | null, at: Date): ToolsRow {
  if (!now) return { desc: problem ? `无法读取：${problem}` : '正在读取', button: '下载', action: null };
  const installed = now.ytdlp !== null;
  if (now.state === 'downloading') {
    if (!installed) return { desc: `正在下载 ${percent(now.progress)}`, button: '下载', action: null };
    return { desc: now.progress > 0 ? `正在更新 ${percent(now.progress)}` : '正在检查更新', button: '检查更新', action: null };
  }
  if (now.state === 'missing') return { desc: '未下载 · 约 80 MB · 用于转写无字幕的 YouTube 视频', button: '下载', action: 'download' };
  if (now.state === 'failed') return { desc: `下载失败：${now.error ?? '原因未知'}`, button: '重试', action: 'download' };
  if (now.error) return { desc: `${versions(now)} · 更新失败，下次使用时重试`, title: now.error, button: '检查更新', action: 'update' };
  const checked = now.checkedAt ? new Date(now.checkedAt) : null;
  const when = checked && !Number.isNaN(checked.getTime()) ? ` · ${agoText(checked, at)}已检查更新` : '';
  return { desc: `${versions(now)}${when}`, button: '检查更新', action: 'update' };
}

/** 点了「下载」「检查更新」、后台做完以后提示条说什么（before 是点之前的样子）；还没做完是 null */
export function toolsDone(before: YouTubeToolsStatus, after: YouTubeToolsStatus): { text: string; alert: boolean } | null {
  if (after.state === 'downloading' || after.state === 'missing') return null;
  if (after.state === 'failed') return { text: `YouTube 工具下载失败：${after.error ?? '原因未知'}`, alert: true };
  if (before.state !== 'ready') return { text: 'YouTube 工具已下载', alert: false };
  if (after.error) return { text: `检查更新失败：${after.error}`, alert: true };
  const changed = before.ytdlp !== after.ytdlp || before.deno !== after.deno;
  return { text: changed ? 'YouTube 工具已更新到最新版本' : 'YouTube 工具已是最新版本', alert: false };
}
