// 推文的配图（DESIGN.md「十、布局」推文配图）：都在字下面、占满正文那一栏。怎么排看 wall.ts：一张铺满（比方形还高的裁到方）、
// 几张齐边排成一排、排不下的左右滑（MediaSlide.tsx）。图下好之前就按原图的宽高排好，下好了不跳。
// 每张各自圆角、各画一圈极细的边；动图（X 的小段 MP4）左下角写「GIF」，视频正中一个播放标记（列表里是能点的播放按钮，详情里引用的推文只是标记）。
// 列表那一行、详情里引用的那条都用它；列表里的视频点正中的按钮就在那一格里放（play，待定第 26 张）；详情里自己的图一张张往下排、不裁，见 MediaStack。
// 原网站拿不到的（媒体下载第 01 张）画白底灰字的替换图，视频的播放标记不画。
// 按意思搜命中了其中一张（hit，搜索第 07 张）：那一格画一圈强调色的框、左右滑的自己滑到它；是视频（动图）的，右下角写命中的那一秒。
import { useEffect, useRef, useState, type CSSProperties } from 'react';
import type { DetailVideo, SemanticMedia } from '../../bridge';
import { Icon } from '../../icons';
import { Picture } from '../../parts';
import { HitTime } from './HitNote';
import { MediaSlide } from './MediaSlide';
import { PlayMark } from './PlayMark';
import { VideoCell } from './VideoCell';
import { wallOf } from './wall';
import './tweet.css';
import './wall.css';

/** 要画的一张：src 是窗口能读的地址（列表是缩略图），还没有是 null */
export interface Shown {
  kind: 'image' | 'clip' | 'video';
  width: number;
  height: number;
  src: string | null;
  /** 拿不到时替换图上的字（lost.ts）；本机存的不给 */
  lostLabel?: string;
}

/** 列表里原地放视频：要第几格的视频（点了才要）；放不了是 null（给的那边自己说一声） */
export type InlinePlay = (tile: number) => Promise<DetailVideo | null>;

type Hit = Pick<SemanticMedia, 'tile' | 'second'> | null;

export function TweetMedia({ media, hit = null, play }: { media: readonly Shown[]; hit?: Hit; play?: InlinePlay }) {
  const wall = wallOf(media);
  if (!wall) return null;
  const cell = (n: number, style?: CSSProperties) => <Cell key={n} one={media[n]!} tile={n} style={style} hit={hit} play={play} />;
  if (wall.kind === 'slide')
    return (
      <MediaSlide ratio={wall.ratio} start={hit?.tile ?? null}>
        {wall.widths.map((width, n) => cell(n, { width: `${width * 100}%` }))}
      </MediaSlide>
    );
  return (
    <div className="tw-media" data-wall={wall.kind} style={{ aspectRatio: String(wall.ratio) }}>
      {/* 份数乘 100：加起来不到 1 时 flex 不会占满 */}
      {wall.kind === 'one' ? cell(0) : wall.shares.map((share, n) => cell(n, { flexGrow: share * 100 }))}
    </div>
  );
}

function Cell({ one, tile, style, hit, play }: { one: Shown; tile: number; style?: CSSProperties; hit: Hit; play?: InlinePlay }) {
  const here = hit?.tile === tile;
  return (
    <div className="tw-media-cell" data-hit={here || undefined} style={style}>
      <Picture src={one.src} edge={false} lostLabel={one.lostLabel} />
      {one.kind === 'clip' && <span className="tw-media-badge">GIF</span>}
      {one.kind === 'video' &&
        !(one.lostLabel && !one.src) &&
        (play ? <PlayHere one={one} tile={tile} play={play} start={here ? hit.second : null} /> : <PlayMark />)}
      {here && hit.second !== null && <HitTime second={hit.second} />}
    </div>
  );
}

/** 列表里视频正中的播放按钮（待定第 26 张）：点它就在这一格里放，不打开详情；点这一格别的地方照旧打开详情 */
function PlayHere({ one, tile, play, start }: { one: Shown; tile: number; play: InlinePlay; start: number | null }) {
  const [video, setVideo] = useState<DetailVideo | null>(null);
  const live = useRef(true);
  useEffect(() => {
    live.current = true;
    return () => {
      live.current = false;
    };
  }, []);
  if (video) return <VideoCell one={{ src: one.src, link: null }} video={video} start={start} inList />;
  return (
    <button
      type="button"
      className="tw-play tw-play-here part-focus"
      aria-label="播放"
      onClick={(event) => {
        event.stopPropagation();
        void play(tile).then((found) => {
          if (found && live.current) setVideo(found);
        });
      }}
    >
      <Icon name="play" size="lg" />
    </button>
  );
}
