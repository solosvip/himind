// 文章、文件、图文、视频在列表那一行里写什么（推文自己挑一句，见 rowGist.ts）：标题就是最要紧的那句，摘要接在后面，图照推文配图那样放在字下面。
// 图：后台给的配图（带原图的宽高）；只有封面的（图文、视频）拿封面当一张。都没有就不放。
// 公众号自己的列表选了不放封面的（articleLook.ts），图那一样由列表去掉（covers 传 false）。
import type { Item, Media } from '../../bridge';

export interface ListFacts {
  title: string;
  summary: string;
  media: readonly Media[];
}

const NONE: readonly Media[] = [];

export function listFacts(item: Item, covers = true): ListFacts {
  return {
    title: item.article?.title || item.note?.title || item.video?.title || item.file?.name || item.lead,
    summary: item.article?.summary || item.file?.summary || '',
    media: covers ? picturesOf(item) : NONE,
  };
}

function picturesOf(item: Item): readonly Media[] {
  if (item.media.length > 0) return item.media;
  const cover = item.note?.cover ?? item.video?.cover;
  if (!cover) return NONE;
  return [{ kind: item.video || item.note?.video ? 'video' : 'image', width: cover.width, height: cover.height, thumb: cover.src }];
}
