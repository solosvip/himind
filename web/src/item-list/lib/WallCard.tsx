// 图墙里的一张（小红书、小绿书、Instagram、抖音、哔哩哔哩、YouTube、本机视频；界面整理第 06 张）：所有图墙同一种画法。
// 图：图文照原图的比例、夹在 3:4 和 4:3 之间，视频 16:9、抖音 3:4；几张图时左上角「1/N」，视频右下角时长（没给时长的画播放标）、悬停时正中浮出播放圆。
// 图右上角是标星、放进分类、更多（CardCorner.tsx，和图片墙共用）。
// 一张图都没有的（哔哩哔哩的纯文字动态，待定第 254 张）：图那一块写它的字，底下不再写一遍。
// 图下面：标题（最多两行，不加粗，图才是主角）；再一行是谁和什么时候，本机的视频写类型和大小。点赞数、分类在详情里看。
// 选中是图外面一圈，不垫灰底块（wallCard.css）。搜索结果里（marks）标题、名字里搜到的词标黄。改了这里的样子，cardHeight.ts 里估的高照着改。
import type { Item } from '../../bridge';
import { Icon } from '../../icons';
import { Avatar, Marked, Picture } from '../../parts';
import { agoText } from '../../shared';
import type { Source } from '../../sources';
import { CardCorner } from './CardCorner';
import { only, type RowActions } from './RowButtons';

export interface WallCardProps {
  item: Item;
  source: Source;
  now: Date;
  actions: RowActions;
  marks?: readonly string[];
}

/** 图文卡片上那张图的比例（宽 / 高）：竖的最高 3:4，横的最矮 4:3 */
export const cardRatio = (item: Item) => {
  const cover = item.note?.cover;
  const own = cover && cover.width > 0 && cover.height > 0 ? cover.width / cover.height : 3 / 4;
  return Math.min(4 / 3, Math.max(3 / 4, own));
};

/** 这一张写什么标题：视频的、图文的，都没有写正文开头 */
export const cardTitle = (item: Item) => item.video?.title ?? item.note?.title ?? item.lead;

/** 一张图都没有的图文：图那一块写字。图还没拿到、图丢了的不算（张数不是 0），照样留着图的位置 */
export const onlyWords = (item: Item) => item.note !== undefined && item.note.count === 0 && !item.note.cover && !item.note.video;

export function WallCard({ item, source, now, actions, marks }: WallCardProps) {
  const { note, video } = item;
  const movie = note ? note.video : video;
  const file = source.local ? video?.file : undefined;
  // 自己拖进来的竖拍视频：封面整幅露出、两侧留底色（16:9 一裁只剩中间一小截）
  const whole = source.local && video?.cover && video.cover.height > video.cover.width;
  const words = onlyWords(item);
  const toAuthor = item.authorId ? only(() => actions.author(item)) : undefined;
  return (
    <>
      <div
        className="card-img"
        data-fit={whole ? 'contain' : undefined}
        data-words={words || undefined}
        style={source.look === 'gallery' ? { aspectRatio: String(cardRatio(item)) } : undefined}
      >
        {words ? (
          <div className="card-words" data-drag-hold="">
            <Marked text={cardTitle(item)} words={marks} />
          </div>
        ) : (
          <Picture src={video?.cover?.src ?? note?.cover?.src ?? null} />
        )}
        {note && note.count > 1 && <span className="card-tag card-count">1/{note.count}</span>}
        {(movie || !note) && (
          <span className="card-play" aria-hidden="true">
            <Icon name="play" size="lg" />
          </span>
        )}
        {movie && (movie.duration || note) && <span className="card-tag card-dur">{movie.duration ?? <Icon name="play" size="sm" />}</span>}
        <CardCorner item={item} actions={actions} />
      </div>
      {!words && (
        <div className="card-title" data-drag-hold="">
          <Marked text={cardTitle(item)} words={marks} />
        </div>
      )}
      <div className="card-meta">
        {file ? (
          <span className="card-who">{`${file.ext} · ${file.size}`}</span>
        ) : (
          <>
            <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="xs" />
            <button type="button" className="card-who part-focus" disabled={!toAuthor} onClick={toAuthor}>
              <Marked text={item.authorName} words={marks} />
            </button>
          </>
        )}
        <time className="card-time" dateTime={item.savedAt.toISOString()}>
          {agoText(item.savedAt, now)}
        </time>
      </div>
    </>
  );
}
