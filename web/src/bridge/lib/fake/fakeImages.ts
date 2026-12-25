// 假外框里拖进来的图片（电脑上的文件第 02 张）：?sources=all&photos=张数 时收着这么多张编造的图，
// 横的、竖的、手机长图、特别扁的、特别长的混着（照 SHAPES 轮着来），从今天往前一天几张
import type { Note } from '../noteProtocol';
import type { WireItem } from '../protocol';
import { picture } from './pictures';

/** 图片的编号从这里起 */
export const PHOTO_IDS = 14_000_001;
/** 卡片上那张缩略图多宽（高按比例） */
const THUMB_W = 480;

const SHAPES: readonly (readonly [number, number, string])[] = [
  [1600, 1200, '海边的灯塔.jpg'],
  [1200, 1600, '阳台上的花.heic'],
  [1170, 2532, '手机截屏.png'],
  [2400, 1600, '山里的清晨.jpg'],
  [1000, 1000, '头像草稿.png'],
  [1600, 900, '发布会海报.webp'],
  [1100, 1500, '旧书封面.jpg'],
  [4000, 600, '全景长卷.jpg'],
  [900, 4200, '整页长截图.png'],
  [1500, 1000, '会议白板.jpg'],
  [800, 800, '转圈动图.gif'],
  [1080, 1350, '咖啡馆一角.avif'],
];

export function fakeImages(count: number, now = new Date()): { items: WireItem[]; notes: Note[] } {
  const items: WireItem[] = [];
  const notes: Note[] = [];
  for (let index = 0; index < count; index++) {
    const id = PHOTO_IDS + index;
    const [width, height, base] = SHAPES[index % SHAPES.length]!;
    const round = Math.floor(index / SHAPES.length);
    const name = round === 0 ? base : base.replace(/(\.\w+)$/, ` ${round + 1}$1`);
    // 和后台一样：列表里的名字不带后缀，会动的另写一句
    const lead = name.replace(/\.\w+$/, '');
    const at = new Date(now.getTime() - index * 5 * 3600_000).toISOString();
    const thumbHeight = Math.max(1, Math.round((THUMB_W * height) / width));
    items.push({
      id,
      source: 'image',
      url: `himind-local:${id}`,
      author_handle: '',
      author_name: '',
      avatar: null,
      lead,
      saved_at: at,
      published_at: at,
      read: true,
      starred: index % 11 === 3,
      categories: [],
      media: [{ kind: 'image', width, height, thumb: picture(id, THUMB_W, thumbHeight), ...(name.endsWith('.gif') && { moving: true as const }) }],
    });
    notes.push({
      id,
      text: '',
      images: [{ src: picture(id, width, height), width, height, file: name, state: 'done', live: null, video: null }],
      body: null,
      original: null,
      comments: [],
      total: null,
      video: null,
      backup: null,
    });
  }
  return { items, notes };
}

/** 拖进假窗口的一张图片：和后台收进来的一样，列表要宽高和小图，点开是原文件一张（不给文件名）。内容不是图的当 1200×900 */
export async function fakeDroppedImage(file: File, id: number, now: Date): Promise<{ item: WireItem; note: Note }> {
  const src = URL.createObjectURL(file);
  const size = await createImageBitmap(file).then(
    (bitmap) => ({ width: bitmap.width, height: bitmap.height }),
    () => ({ width: 1200, height: 900 }),
  );
  const title = file.name.replace(/\.[^.]+$/, '');
  const at = now.toISOString();
  const item: WireItem = {
    id,
    source: 'image',
    url: '',
    author_handle: '',
    author_name: '',
    lead: title,
    published_at: at,
    saved_at: at,
    read: false,
    media: [{ kind: 'image', ...size, thumb: src }],
  };
  const images: Note['images'] = [{ src, ...size, file: null, state: 'done', live: null, video: null }];
  const note: Note = { id, text: '', images, body: null, original: null, comments: [], total: null, video: null, backup: null };
  return { item, note };
}
