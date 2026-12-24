// 装原版的框和外面的网页之间的话（公众号这条线第 03 张）：框里 himind 自己那一小段（frame.ts）经 postMessage 说，
// 外面的 OriginalPage 只认这几句、只认自己那个框发来的，别的一律不理；外面说三句给框里：哪几组键归窗口（pageKeys）、哪几张图只在备份里（pageBackup）、
// 要标黄的是哪几处（pageMarks）。
// 框里那一段照 frameProtocol.ts，不引用这里（这里带着整个 bridge）：两边的写法由 pageMessages.test.ts 对着。

import { isWechatVideoId } from '../../bridge';
import type { KeyPress } from '../../shortcuts';
import { pageColor } from './pageColor';

/** 每句话都带着这个记号 */
export const PAGE_MESSAGE = 'himind-page';

export type PageMessage =
  /** 原版多高（框跟着一样高，详情整个一起滚）；正文那一栏在框里的左边和宽（原版下面那块 himind 信息照它摆），读不懂是 null；
      标题背后的颜色（整个详情跟着它），没有、太深、读不懂是 null */
  | { kind: 'height'; height: number; column: PageColumn | null; background: string | null }
  /** 普通网页的原版量之前请外面把框排成这么高（网页这条线第 03 张）：只排，不当成它有多高 */
  | { kind: 'screen'; height: number }
  /** 普通网页比框宽时要排多宽才放得下；0 是放得下 */
  | { kind: 'width'; width: number }
  /** 点了微信的小部件（视频、视频号、商品这些 himind 里动不了的）：在浏览器里打开原文 */
  | { kind: 'open' }
  /** 点了正文里的图：看大图。images 是能看大图的那几张（框里的地址、原图多大，没载入是 0），box 是点的那张在框里的那一块 */
  | { kind: 'image'; images: PageImage[]; index: number; box: PageBox }
  /** 焦点在框里时按了归窗口的键（框里那一段认的，见 frameKeys.ts）：当成在窗口里按的 */
  | { kind: 'key'; press: PagePress }
  /** 只在备份里、在占位的那几张现在在框里哪一块（待定第 154 张）：在那儿画替换图和「从备份恢复」；一张都没了是空的 */
  | { kind: 'lost'; lost: PageLost[] }
  /** 原版里的视频（公众号这条线第 20 张）现在在框里哪一块：点了的那段就在那儿放；一段都没有是空的 */
  | { kind: 'videos'; videos: PageVideo[] }
  /** 点了原版里的一段视频（video 是微信给的编号 wxv_…）：就在那一块放，不去浏览器 */
  | { kind: 'video'; video: string }
  /** 第几回问的标好了，该看的是框里哪一块（搜的词是头一处，一句原话是整句）；这一篇里没有是 null。width 是量的时候框多宽 */
  | ({ kind: 'marked' } & PageMarked);

export interface PageMarked {
  ask: number;
  box: PageBox | null;
  width: number;
}

/** 按的是哪颗键（认位置的 code、打出来的 key）、按着哪几个修饰键、是不是按住不放连着来的 */
export type PagePress = KeyPress & Pick<KeyboardEvent, 'key' | 'repeat'>;

/** 告诉框里那一段哪几组键归窗口（shortcuts 的 pageOnlyKeys） */
export const pageKeys = (combos: readonly string[]) => ({ type: PAGE_MESSAGE, kind: 'keys', combos: [...combos] });

/** 告诉框里那一段哪几张图只在备份里（「图片」文件夹里的名字，后台的 backup.images；待定第 154 张），
 *  其中原版里写着原地址的是哪个地址（后台的 links：名字 → 原地址） */
export const pageBackup = (names: readonly string[], links: Readonly<Record<string, string>> = {}) => ({
  type: PAGE_MESSAGE,
  kind: 'backup',
  names: [...names],
  links: { ...links },
});

/** 告诉框里那一段要标黄的是哪几处：搜的词，或者知识库点过来的一句原话（quoted）；一处都不标给空的。ask 是第几回问，回话照它对上号 */
export const pageMarks = (ask: number, words: readonly string[], quoted: boolean, color: string) =>
  ({ type: PAGE_MESSAGE, kind: 'marks', ask, words: [...words], quoted, color });

/** 原版里的一段视频：微信给的编号、在框里哪一块（那个小部件整块） */
export interface PageVideo {
  video: string;
  box: PageBox;
}

/** 占位的一张：「图片」文件夹里的名字、在框里哪一块 */
export interface PageLost {
  name: string;
  box: PageBox;
}

export interface PageImage {
  src: string;
  width: number;
  height: number;
}

export interface PageColumn {
  left: number;
  width: number;
}

export interface PageBox {
  left: number;
  top: number;
  width: number;
  height: number;
}

/** 一篇原版里的图最多认这么多张、地址最长这么长（再多再长当漏网的东西不理） */
const MAX_IMAGES = 1000;
const MAX_SRC = 2048;
/** 一颗键的名字最长这么长（「NumpadEnter」「ArrowDown」这些，再长当漏网的东西） */
const MAX_KEY_NAME = 32;
const MAX_SCREEN = 40000;

const size = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value) && value >= 0;
/** 排成多宽、一屏多高：大得不像屏幕的当漏网的东西不理 */
const length = (value: unknown): value is number => size(value) && value <= MAX_SCREEN;
const place = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value);

function parseImage(value: unknown): PageImage | null {
  if (typeof value !== 'object' || value === null) return null;
  const { src, width, height } = value as Record<string, unknown>;
  return typeof src === 'string' && src.length <= MAX_SRC && size(width) && size(height) ? { src, width, height } : null;
}

function parseBox(value: unknown): PageBox | null {
  if (typeof value !== 'object' || value === null) return null;
  const { left, top, width, height } = value as Record<string, unknown>;
  return place(left) && place(top) && size(width) && size(height) ? { left, top, width, height } : null;
}

function parseColumn(value: unknown): PageColumn | null {
  if (typeof value !== 'object' || value === null) return null;
  const { left, width } = value as Record<string, unknown>;
  return place(left) && size(width) ? { left, width } : null;
}

const keyText = (value: unknown): value is string => typeof value === 'string' && value.length <= MAX_KEY_NAME;

function parseKeyMessage(message: Record<string, unknown>): PageMessage | null {
  const { code, key, ctrlKey, altKey, shiftKey, metaKey, repeat } = message;
  if (!keyText(code) || !keyText(key)) return null;
  if ([ctrlKey, altKey, shiftKey, metaKey, repeat].some((one) => typeof one !== 'boolean')) return null;
  return { kind: 'key', press: { code, key, ctrlKey, altKey, shiftKey, metaKey, repeat } as PagePress };
}

function parseLostMessage(message: Record<string, unknown>): PageMessage | null {
  const { lost } = message;
  if (!Array.isArray(lost) || lost.length > MAX_IMAGES) return null;
  const parsed = lost.map((one: unknown) => {
    if (typeof one !== 'object' || one === null) return null;
    const { name, box } = one as Record<string, unknown>;
    const place = parseBox(box);
    return typeof name === 'string' && name.length > 0 && name.length <= MAX_SRC && place ? { name, box: place } : null;
  });
  return parsed.some((one) => one === null) ? null : { kind: 'lost', lost: parsed as PageLost[] };
}

function parseImageMessage(message: Record<string, unknown>): PageMessage | null {
  const { images, index } = message;
  if (!Array.isArray(images) || images.length === 0 || images.length > MAX_IMAGES) return null;
  if (typeof index !== 'number' || !Number.isInteger(index) || index < 0 || index >= images.length) return null;
  const parsed = images.map(parseImage);
  const box = parseBox(message.box);
  if (!box || parsed.some((one) => one === null)) return null;
  return { kind: 'image', images: parsed as PageImage[], index, box };
}

function parseVideosMessage(message: Record<string, unknown>): PageMessage | null {
  const { videos } = message;
  if (!Array.isArray(videos) || videos.length > MAX_IMAGES) return null;
  const parsed = videos.map((one: unknown) => {
    if (typeof one !== 'object' || one === null) return null;
    const { video, box } = one as Record<string, unknown>;
    const place = parseBox(box);
    return typeof video === 'string' && isWechatVideoId(video) && place ? { video, box: place } : null;
  });
  return parsed.some((one) => one === null) ? null : { kind: 'videos', videos: parsed as PageVideo[] };
}

export function parsePageMessage(data: unknown): PageMessage | null {
  if (typeof data !== 'object' || data === null) return null;
  const message = data as Record<string, unknown>;
  if (message.type !== PAGE_MESSAGE) return null;
  if (message.kind === 'open') return { kind: 'open' };
  if (message.kind === 'screen') return length(message.height) && message.height > 0 ? { kind: 'screen', height: message.height } : null;
  if (message.kind === 'width') return length(message.width) ? { kind: 'width', width: Math.ceil(message.width) } : null;
  if (message.kind === 'image') return parseImageMessage(message);
  if (message.kind === 'key') return parseKeyMessage(message);
  if (message.kind === 'lost') return parseLostMessage(message);
  if (message.kind === 'videos') return parseVideosMessage(message);
  if (message.kind === 'video') return typeof message.video === 'string' && isWechatVideoId(message.video) ? { kind: 'video', video: message.video } : null;
  if (message.kind === 'marked') {
    const { ask, width } = message;
    const box = parseBox(message.box);
    return typeof ask === 'number' && size(width) && (box || message.box === null) ? { kind: 'marked', ask, box, width } : null;
  }
  if (message.kind === 'height' && typeof message.height === 'number' && Number.isFinite(message.height) && message.height >= 0) {
    return { kind: 'height', height: Math.ceil(message.height), column: parseColumn(message.column), background: pageColor(message.background) };
  }
  return null;
}
