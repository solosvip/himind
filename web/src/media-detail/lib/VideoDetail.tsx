// 视频的详情挑哪一份：YouTube 的标题、简介能翻译、有数字那一行（YouTubeDetail，YouTube这条线第 05 张），别的视频照视频详情那一份排（VideoBody）。
import { VideoBody, type VideoDetailProps } from './VideoBody';
import { YouTubeDetail } from './YouTubeDetail';

export type { VideoDetailProps } from './VideoBody';

export function VideoDetail(props: VideoDetailProps) {
  return props.source?.id === 'youtube' ? <YouTubeDetail {...props} /> : <VideoBody {...props} />;
}
