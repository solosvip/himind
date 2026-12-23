// 设置「统计」的「占用空间」分哪几段（统计页第 04 张，照用户看过的小样）：用「已用空间」那一回数的，不另数。
// 蓝的是你存的（视频、图片、正文），灰的是 himind 自己用的（本地模型、语义搜索索引、数据库和其他）。
// 六段加起来就是资料库一共多大，和「资料库」页的已用空间对得上：那边的「收藏」是这边的视频＋图片＋正文，「本地模型」一样，
// 数据库、缓存、其他三段是这边的语义搜索索引＋数据库和其他。
import type { Storage, StorageMedia, StoragePart } from '../../bridge';
import { sizeText } from '../../shared';

export type SpaceKey = 'video' | 'image' | 'text' | 'models' | 'index' | 'rest';

export interface SpaceSlice {
  key: SpaceKey;
  name: string;
  bytes: number;
}

/** 分好的六段；一回都没数过、升级前数的那一份（没分开数媒体、没单独数语义索引）是 null，等数完 */
export function spaceSlices(storage: Storage): SpaceSlice[] | null {
  const { measuredAt, media, semanticIndex } = storage;
  if (!measuredAt || media.length === 0 || semanticIndex === null) return null;
  const parts = (...names: StoragePart[]) => storage.parts.reduce((sum, part) => sum + (names.includes(part.name) ? part.bytes : 0), 0);
  const kinds = (...names: StorageMedia[]) => media.reduce((sum, one) => sum + (names.includes(one.name) ? one.bytes : 0), 0);
  const video = kinds('video');
  const image = kinds('image', 'clip', 'avatar');
  return [
    { key: 'video', name: '视频', bytes: video },
    { key: 'image', name: '图片', bytes: image },
    // 收藏里别的：内容.md、视频文字、原始数据
    { key: 'text', name: '正文', bytes: Math.max(0, parts('items') - video - image) },
    { key: 'models', name: '本地模型和运行环境', bytes: parts('models', 'runtimes') },
    { key: 'index', name: '语义搜索索引', bytes: semanticIndex },
    { key: 'rest', name: '数据库和其他', bytes: Math.max(0, parts('database', 'cache', 'other') - semanticIndex) },
  ];
}

/** 一段下面写多大：本地模型没下写「未下载」、语义索引没建写「未建立」（和「资料库」页一样，不写「0 KB」） */
export function sliceSize({ key, bytes }: SpaceSlice): string {
  if (bytes === 0 && key === 'models') return '未下载';
  if (bytes === 0 && key === 'index') return '未建立';
  return sizeText(bytes);
}
