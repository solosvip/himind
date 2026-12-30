// 一条收藏在这几页里叫什么：标题，没有标题的是正文；只有图的写几张图。
import type { Item } from '../../bridge';
import { listFacts } from '../../item-list';
import { sourceById } from '../../sources';

export function titleOf(item: Item): string {
  const { title, media } = listFacts(item), text = title.replace(/\s+/g, ' ').trim();
  if (text) return text;
  const videos = media.filter((one) => one.kind === 'video').length, pictures = media.length - videos;
  return pictures ? `${pictures} 张图` : videos ? '一段视频' : '无标题';
}

/** 谁的：作者，没有作者的写来源 */
export const whoOf = (item: Item) => item.authorName || sourceById(item.source)?.name || '';
