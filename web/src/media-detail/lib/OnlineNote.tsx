// 在播放区里在线放着哔哩哔哩官方的播放器时，信息行下面说一句（哔哩哔哩这条线第 07 张）：现在是 360P，想看清楚的可以下到本机；
// 下好了不打断正在看的，给一颗按钮换过去。没下成的由 MissingVideo 写原因、重试。
import type { FileState } from '../../media-files';
import { Button } from '../../parts';

export interface OnlineNoteProps {
  state: FileState;
  progress: number | null;
  onDownload(): void;
  onPlayLocal(): void;
}

export function OnlineNote({ state, progress, onDownload, onPlayLocal }: OnlineNoteProps) {
  if (state === 'failed' || state === 'gone') return null;
  const [title, detail] =
    state === 'done'
      ? ['视频已下载', '可切换到本机视频，画面更清晰。']
      : state === 'pending'
        ? [progress === null ? '正在下载' : `正在下载 ${progress}%`, '下载完成后可切换到本机视频。']
        : ['正在以 360P 在线播放', '下载到本机后可播放更清晰的画面。'];
  return (
    <div className="vd-callout vd-missing" data-online={state}>
      <div className="vd-missing-text">
        <div className="vd-callout-t">{title}</div>
        <div className="vd-callout-s">{detail}</div>
      </div>
      {state === 'remote' && (
        <Button size="sm" onClick={onDownload}>
          下载
        </Button>
      )}
      {state === 'done' && (
        <Button size="sm" onClick={onPlayLocal}>
          播放本机视频
        </Button>
      )}
    </div>
  );
}
