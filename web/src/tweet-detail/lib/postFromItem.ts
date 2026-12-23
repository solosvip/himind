// 详情还没要到时先照列表里那一行画的那一条（推文详情、Reddit 帖子的详情都用，Reddit这条线第 02 张从 TweetDetail 挪出来）。
import type { Item, Post } from '../../bridge';
import { fromSite } from '../../tweet';

/** 详情还没要到（或没要到）时照列表里那一行先画：图先只占位置（要到了换原图），没要到就用列表的缩略图 */
export function postFromItem(item: Item, useThumbs: boolean): Post {
  return {
    id: String(item.id),
    url: item.url,
    authorHandle: item.authorHandle,
    authorName: item.authorName,
    avatar: item.avatar,
    text: item.lead,
    publishedAt: item.publishedAt,
    stats: item.stats,
    media: item.media.map((one) => ({
      kind: one.kind,
      width: one.width,
      height: one.height,
      src: useThumbs ? one.thumb : null,
      // 不下载的缩略图是原网站的地址，先照「从原网站看」画；原网站拿不到的直接画替换图（媒体下载第 01 张）
      state: one.gone ? 'gone' : useThumbs && one.thumb ? (fromSite(one.thumb) ? 'remote' : 'done') : 'pending',
      error: null,
      link: null,
      video: null,
      file: null,
    })),
    quote: null,
    article: null,
  };
}
