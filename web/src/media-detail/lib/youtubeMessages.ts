// 视频详情里嵌着的 YouTube 中转页（后台的 YouTubeEmbedRoutes，YouTube这条线第 05 张）和窗口来回说的话，消息都带 himind: 'youtube'。
// 中转页 → 窗口：ready（能放了）、time（放到第几秒）、state（YouTube 的播放状态，1 是在放）、error（YouTube 不给放）、offline（播放器程序要不来）；
// 窗口 → 中转页：seek（跳到第几秒接着放）。读不懂的一律不理。
export type YouTubeEvent =
  | { type: 'ready'; duration: number | null }
  | { type: 'time'; at: number }
  | { type: 'state'; playing: boolean }
  | { type: 'error'; code: number | null }
  | { type: 'offline' };

const fields = (data: unknown): Record<string, unknown> | null =>
  typeof data === 'object' && data !== null && (data as Record<string, unknown>).himind === 'youtube' ? (data as Record<string, unknown>) : null;

const seconds = (value: unknown): number | null => (typeof value === 'number' && Number.isFinite(value) && value >= 0 ? value : null);

export function readYouTube(data: unknown): YouTubeEvent | null {
  const message = fields(data);
  if (!message) return null;
  switch (message.type) {
    case 'ready':
      return { type: 'ready', duration: seconds(message.duration) };
    case 'time': {
      const at = seconds(message.at);
      return at === null ? null : { type: 'time', at };
    }
    case 'state':
      return typeof message.state === 'number' ? { type: 'state', playing: message.state === 1 } : null;
    case 'error':
      return { type: 'error', code: typeof message.code === 'number' ? message.code : null };
    case 'offline':
      return { type: 'offline' };
    default:
      return null;
  }
}

/** 叫中转页跳到第 at 秒接着放 */
export const seekMessage = (at: number) => ({ himind: 'youtube', type: 'seek', at });
