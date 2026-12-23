// 框里那一小段（frame.ts）说话的写法、读外面说的哪几组键归窗口；外面的网页按 pageMessages.ts 读、写，两边由 pageMessages.test.ts 对着。
// 只给 frame.ts 用：它单独打包，窗口那边不能引用这里（见 pageMessages.ts 开头）。
import { lostList, type LostList } from './frameLost';

export const FRAME_MESSAGE = 'himind-page';

type FrameImage = { src: string; width: number; height: number };
type FrameBox = { left: number; top: number; width: number; height: number };

/** 正文那一栏在框里的左边和宽（原版下面那块 himind 信息照它摆） */
export type FrameColumn = { left: number; width: number };

/** 原版多高、正文那一栏在哪、标题背后是什么颜色（读到的写法，一层底色都没有是 null）：有一样变了才说 */
export const frameHeight = (height: number, column: FrameColumn | null, background: string | null) =>
  ({ type: FRAME_MESSAGE, kind: 'height', height, column, background });
/** 普通网页的原版量之前：请外面把框排成这么高（网页这条线第 03 张，webPage.ts 的 settle），量完再说真的多高 */
export const frameScreen = (height: number) => ({ type: FRAME_MESSAGE, kind: 'screen', height });
/** 普通网页比框宽：要排多宽才放得下，外面照它排、整个缩小；0 是放得下 */
export const frameWidth = (width: number) => ({ type: FRAME_MESSAGE, kind: 'width', width });
export const frameOpen = () => ({ type: FRAME_MESSAGE, kind: 'open' });
type Press = Pick<KeyboardEvent, 'code' | 'key' | 'ctrlKey' | 'altKey' | 'shiftKey' | 'metaKey' | 'repeat'>;

/** 按了归窗口的键：照原样交出去（按住不放的也说，窗口里防按住回车连着确认要认它），外面当成在窗口里按的 */
export const frameKey = ({ code, key, ctrlKey, altKey, shiftKey, metaKey, repeat }: Press) =>
  ({ type: FRAME_MESSAGE, kind: 'key', code, key, ctrlKey, altKey, shiftKey, metaKey, repeat });

/** 一组键最长多长（最长的「ctrl+alt+shift+cmd+BracketRight」31 个字，留足余地）、最多几组；再多再长当漏网的东西不理 */
const MAX_COMBO = 64;
const MAX_COMBOS = 200;

/** 外面说哪几组键归窗口（pageMessages 的 pageKeys 写的）；读不懂是 null */
export function parseFrameKeys(data: unknown): string[] | null {
  if (typeof data !== 'object' || data === null) return null;
  const { type, kind, combos } = data as Record<string, unknown>;
  if (type !== FRAME_MESSAGE || kind !== 'keys' || !Array.isArray(combos) || combos.length > MAX_COMBOS) return null;
  return combos.every((one) => typeof one === 'string' && one.length <= MAX_COMBO) ? (combos as string[]) : null;
}

/** 点了正文里的图：能看大图的那几张（框里的地址、原图多大）、点的是第几张、它在框里的那一块 */
export const frameImage = (images: FrameImage[], index: number, box: FrameBox) => ({ type: FRAME_MESSAGE, kind: 'image', images, index, box });

/** 只在备份里、在占位的那几张（「图片」文件夹里的名字）现在在框里哪一块（待定第 154 张）：有一样变了才说，一张都没了也说（空的） */
export const frameLost = (lost: { name: string; box: FrameBox }[]) => ({ type: FRAME_MESSAGE, kind: 'lost', lost });

/** 原版里的视频（公众号这条线第 20 张）现在在框里哪一块：有一样变了才说，一段都没有也说（空的） */
export const frameVideos = (videos: { video: string; box: FrameBox }[]) => ({ type: FRAME_MESSAGE, kind: 'videos', videos });
/** 点了原版里的一段视频：外面就在那一块放 */
export const frameVideo = (video: string) => ({ type: FRAME_MESSAGE, kind: 'video', video });

/** 外面说哪几张只在备份里、写着原地址的是哪个地址（pageMessages 的 pageBackup 写的）；读不懂是 null */
export function parseFrameBackup(data: unknown): LostList | null {
  if (typeof data !== 'object' || data === null) return null;
  const { type, kind, names, links } = data as Record<string, unknown>;
  return type === FRAME_MESSAGE && kind === 'backup' ? lostList(names, links) : null;
}
