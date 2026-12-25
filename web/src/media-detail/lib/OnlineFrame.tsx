// 播放区里嵌着的哔哩哔哩官方播放器（哔哩哔哩这条线第 07 张）：载入好以前先露封面、正中的圆里转一圈，好了框再淡出来。
// referrerPolicy 一定要写：himind 整页不带来路（index.html），苹果的网页内核里嵌着的页跟着这一条走，播放器取视频时也就不带来路，
// 哔哩哔哩的视频服务器回 403，画面一直黑着（2026-12-24 真试出来的；有几台不查来路，碰巧能放）。himind:// 自己的地址不会带出去。
import { Picture } from '../../parts';
import type { OnlinePlayer } from './useOnlinePlayer';

export interface OnlineFrameProps {
  src: string;
  online: OnlinePlayer;
  cover: string | null;
  title: string;
}

export function OnlineFrame({ src, online, cover, title }: OnlineFrameProps) {
  return (
    <div className="vd-embed" data-phase={online.phase}>
      <Picture src={cover} edge={false} />
      {online.phase === 'loading' && (
        <span className="vd-play" role="status" aria-label="正在载入">
          <i className="vd-turn" />
        </span>
      )}
      <iframe
        key={online.round}
        className="vd-embed-frame"
        src={src}
        title={title}
        onLoad={online.onLoad}
        referrerPolicy="strict-origin-when-cross-origin"
        allow="autoplay; encrypted-media; fullscreen"
        allowFullScreen
      />
    </div>
  );
}
