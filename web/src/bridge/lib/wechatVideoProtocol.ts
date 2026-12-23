// 公众号原版里点了一段视频（公众号这条线第 20 张，后台的 WechatVideoAPI）：问后台这段视频取不取得到；后台去微信现取，不下载。
// 播放器的地址是 himind://files/wxvideo/<收藏编号>/<wxv_…>，外框转给后台、后台按段去微信取（wechatVideoAddress），点了就能先放起来；
// 问一声是为了取不到时知道为什么（播放器出错说不出原因），也知道这段视频在资料库里叫什么、下没下（第 23 张：播放器上的下载、删除照它）。
// 格式和样例对着（app/Tests/Samples/WindowMessages.json 的 playWechatVideo、wechatVideo）。
import { isFields, isInteger } from './guards';

export const WECHAT_VIDEO_PATH = '/v1/items/wechat-video';
export const wechatVideoBody = (id: number, video: string) => ({ id, video });

/** 微信给视频的编号：wxv_ 后面一串数字（后台 ListImage.wechatVideo 一样认） */
export const isWechatVideoId = (video: string) => /^wxv_\d{1,60}$/.test(video);

/** 播放器的地址（后台回的 src 也是它） */
export const wechatVideoAddress = (id: number, video: string) => `himind://files/wxvideo/${id}/${video}`;

/** 下没下：和详情里的文件一样写 */
export type WechatVideoState = 'done' | 'pending' | 'failed' | 'remote' | 'gone';
const STATES: readonly string[] = ['done', 'pending', 'failed', 'remote', 'gone'] satisfies WechatVideoState[];

export interface WechatVideo {
  src: string;
  width: number;
  height: number;
  /** 多少秒 */
  duration: number;
  /** 这段视频在资料库「视频」里叫什么、下没下；后台还没记它（以前存的还没补记）是 null */
  file: { name: string; state: WechatVideoState } | null;
}

export function parseWechatVideo(raw: unknown): WechatVideo | null {
  if (!isFields(raw) || typeof raw.src !== 'string' || !raw.src.startsWith('himind://files/wxvideo/')) return null;
  const { width, height, duration, file, state } = raw;
  if (!isInteger(width) || !isInteger(height) || width < 0 || height < 0) return null;
  if (typeof duration !== 'number' || !Number.isFinite(duration) || duration < 0) return null;
  const known = typeof file === 'string' && file !== '' && typeof state === 'string' && STATES.includes(state);
  return { src: raw.src, width, height, duration, file: known ? { name: file, state: state as WechatVideoState } : null };
}
