// 多张图里夹着的一段视频（Instagram这条线第 03 张）：轮播里就在那一格放，和视频笔记是同一个播放器（VideoBox）。
// 翻到它才去要这段视频，没翻到的只有封面（十段视频的一条，不能一打开就要十份）；要过的留着，翻回来接着从停的地方放。
// 翻走就停；焦点还在播放器里的一起放掉，不然空格会让看不见的那段又响起来。
import { useEffect, useRef, useState } from 'react';
import { VideoBox, type VideoBoxProps } from './VideoBox';

export function SlideVideo({ shown, video, ...box }: VideoBoxProps & { shown: boolean }) {
  const root = useRef<HTMLDivElement>(null);
  const [seen, setSeen] = useState(shown);
  if (shown && !seen) setSeen(true);
  useEffect(() => {
    const el = root.current;
    if (shown || !el) return;
    el.querySelector('video')?.pause();
    if (document.activeElement instanceof HTMLElement && el.contains(document.activeElement)) document.activeElement.blur();
  }, [shown]);
  return (
    <div ref={root} className="note-slide-video" inert={!shown}>
      <VideoBox {...box} video={seen ? video : null} />
    </div>
  );
}
