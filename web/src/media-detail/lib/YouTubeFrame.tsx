// 视频详情的播放区里嵌着的 YouTube 官方播放器（YouTube这条线第 05 张）：框里是后台给的本机中转页，铺满播放区；
// YouTube 说能放以前框是透明的、先露封面，说能放了框再淡出来（useYouTubeEmbed 管到哪一步）。
import { Picture } from '../../parts';
import type { YouTubeEmbed } from './useYouTubeEmbed';

export interface YouTubeFrameProps {
  embed: string;
  youtube: YouTubeEmbed;
  cover: string | null;
  title: string;
}

export function YouTubeFrame({ embed, youtube, cover, title }: YouTubeFrameProps) {
  return (
    <div className="vd-yt" data-phase={youtube.phase}>
      <Picture src={cover} edge={false} />
      <iframe
        key={youtube.round}
        ref={youtube.frame}
        className="vd-yt-frame"
        src={embed}
        title={title}
        allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
        allowFullScreen
      />
    </div>
  );
}
