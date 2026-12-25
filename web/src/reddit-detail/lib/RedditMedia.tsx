// 帖子的图和视频（Reddit这条线第 03、04 张），放在标题和原帖之间，和 Reddit 一样：
// 一张图、视频照推文的排法（tweet-detail 的 PostMedia：不裁、点了看大图，右键看大图、下载、导出；视频在原处放、能另下一档）；
// 几张图借图文详情那份一次翻一张（note-detail 的 Carousel：← → 键、两边的箭头、两指轻扫，右上角「2/5」，翻页点是 Reddit 的橙）。
// 帖子以字为主：几张图那一块最高和宽一样（竖图整张放进去、两边露浅灰底，不裁），不像小红书那样竖着占满。
import type { CSSProperties } from 'react';
import type { DetailBackup, DetailMedium, Item, NoteImage, Post, Shell } from '../../bridge';
import { Carousel, frameRatio } from '../../note-detail';
import { PostMedia } from '../../tweet-detail';
import { saveName } from '../../viewer';

export interface RedditMediaProps {
  /** 画出来的那份（翻译过的照译文；要到详情之前是照列表那一行拼的） */
  post: Post;
  item: Item;
  shell: Shell;
  backup: DetailBackup | null;
  onOpen(url: string): void;
}

export function RedditMedia({ post, item, shell, backup, onOpen }: RedditMediaProps) {
  const media = post.media;
  if (media.length === 0) return null;
  const gallery = media.length > 1 && media.every((one) => one.kind === 'image');
  if (!gallery) {
    return (
      <div className="rdd-media">
        <PostMedia post={post} onOpen={onOpen} />
      </div>
    );
  }
  const images = media.map(noteImage);
  const names = images.map((_, k) => saveName(item.authorHandle, item.publishedAt, k + 1, images.length));
  // 图框的宽比高（轮播的样式照 --r 画框）：照第一张，最高和宽一样
  const ratio = Math.max(1, frameRatio(images[0]));
  return (
    <div className="rdd-media" style={{ '--r': ratio.toFixed(4) } as CSSProperties}>
      <Carousel
        key={item.id}
        images={images}
        ratio={ratio}
        names={names}
        tone="reddit"
        shell={shell}
        restore={{ item: item.id, backup }}
      />
    </div>
  );
}

/** 轮播认的那种：还没有地址（在下、没下成）的先画空的，状态照原样 */
const noteImage = (one: DetailMedium): NoteImage => ({
  src: one.src ?? '',
  width: one.width,
  height: one.height,
  file: one.file,
  state: one.state,
  live: null,
  video: null,
});
