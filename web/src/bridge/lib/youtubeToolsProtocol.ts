// YouTube 工具（后台的 YouTubeToolsAPI，YouTube这条线第 08 张）：没有字幕的 YouTube 视频转文字前要下的两样小工具（yt-dlp 和 Deno）。
// 不打进安装包，头一回在这样的视频上点「转写」时后台回 412，详情问一句「要先下载 YouTube 工具」，答应了带 tools: true 再点一回；
// 设置「视频转写」一组里那一行照 status 写下好没有、在下到几成、各是哪一版，点「检查更新」「下载」是 POST action。
// 样例在 app/Tests/Samples/WindowMessages.json 的 youtubeTools、youtubeToolsDownloading、youtubeToolsKept。

export const YOUTUBE_TOOLS_PATH = '/v1/youtube-tools';
/** 点「转写」时工具没下好、没答应先下：后台回这个状态（reason 是 tools） */
export const YOUTUBE_TOOLS_NEED_STATUS = 412;
/** 要下、要导出的里面有哔哩哔哩的视频时后台说的那句（YouTubeToolsAPI.needForBili，哔哩哔哩这条线第 06 张）：照它认是哪种视频要用 */
export const BILI_TOOLS_NEED = '下载哔哩哔哩视频要先下载视频下载工具（约 80 MB），只下这一次，以后 himind 自己更新';
/** 点「转写」的是没下到本机的哔哩哔哩视频时后台说的那句（needToTranscribeBili，哔哩哔哩这条线第 08 张） */
export const BILI_TRANSCRIBE_NEED = '转写哔哩哔哩视频要先下载视频下载工具（约 80 MB），只下这一次，以后 himind 自己更新';
/** 转写那一行在等工具下好时写的「在等谁」（Transcript.waitingFor），下到几成照 progress；哔哩哔哩的另写一样 */
export const YOUTUBE_TOOLS_DOWNLOADING = '下载 YouTube 工具';
export const BILI_TOOLS_DOWNLOADING = '下载视频下载工具';
/** 在等的是不是工具下好 */
export const waitsForTools = (who: string): boolean => who === YOUTUBE_TOOLS_DOWNLOADING || who === BILI_TOOLS_DOWNLOADING;

export const YOUTUBE_TOOLS_STATES = ['missing', 'downloading', 'ready', 'failed'] as const;
export type YouTubeToolsState = (typeof YOUTUBE_TOOLS_STATES)[number];
export type YouTubeToolsAction = 'download' | 'update';

export interface YouTubeToolsStatus {
  /** missing 还没下过；downloading 在下（头一回、换新版都是）；ready 能用；failed 头一回没下成 */
  state: YouTubeToolsState;
  /** 在下时下到几成（0 到 1） */
  progress: number;
  /** 没下成、上回换新版没成的原因 */
  error: string | null;
  /** 下好的两样各是哪一版 */
  ytdlp: string | null;
  deno: string | null;
  /** 上回看 GitHub 上有没有新版（ISO 8601） */
  checkedAt: string | null;
}

const text = (value: unknown): string | null => (typeof value === 'string' && value !== '' ? value : null);

export function parseYouTubeTools(body: unknown): YouTubeToolsStatus | null {
  if (typeof body !== 'object' || body === null) return null;
  const raw = body as Record<string, unknown>;
  const state = YOUTUBE_TOOLS_STATES.find((one) => one === raw.state);
  if (!state || typeof raw.progress !== 'number' || !Number.isFinite(raw.progress)) return null;
  return {
    state,
    progress: Math.min(1, Math.max(0, raw.progress)),
    error: text(raw.error),
    ytdlp: text(raw.ytdlp),
    deno: text(raw.deno),
    checkedAt: text(raw.checked_at),
  };
}

export const youtubeToolsActionBody = (action: YouTubeToolsAction) => ({ action });
