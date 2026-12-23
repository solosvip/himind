// 原版里点了一段公众号自己的视频（公众号这条线第 20 张，用户定「点了现取，就在文章里那一块放」）：在那个小部件上盖 himind 的播放器
// （player 模块，推文视频那个）放，不去浏览器。地址是外框认的 himind://files/wxvideo/…，存好在资料库里的后台给本机那份，没存的后台按段去微信现取；
// 点了马上盖上、放起来，等数据时播放器自己转那个圈；同时问后台取不取得到（OriginalPage 里），取不到拿掉，提示条说为什么，在浏览器里打开原文。
// 盖在框上面、照框里说的位置摆（frameVideos.ts）：前面的图下好了往下挪、框变宽变窄缩放了，框里再说一回，这里跟着挪。
// 下载、删除已下载的（第 23 张，对齐推文的视频）：问后台回来说了这段在资料库里叫什么，播放器「⋯」和右键菜单里就有「下载视频」
// （在下时「正在下载」）、下好的「删除已下载的视频」；只有一档，不分清晰度。下好了地址不变，后台换成给本机那份。
// 导出视频（第三步）：交给 media-files 的导出那件活，名字照原版里的图导出时的起法（OriginalPage 给）。
// 信息表「视频文字」里点了时间（from，第 25 张）：刚盖上的从那一秒起放（播放器的 startAt），已经在放的跳过去；播放器滚到眼前。
// 盖着的那一块写着是哪段视频（data-video）：信息表的文字稿照它找到这段的 <video>，跟着放到哪亮（待定第 177 张，ArticlePage 的 clockOf）。
import { useEffect, useRef, useState, type CSSProperties } from 'react';
import type { Shell, WechatVideo } from '../../bridge';
import { downloadFile, exportVideo, removeFile, useFileState, videoFileEntries } from '../../media-files';
import { addContextEntries } from '../../parts';
import { VideoPlayer } from '../../player';
import type { PageBox } from './pageMessages';

/** 放原版里哪一段视频（视频编号 wxv_…）、从第几秒起 */
export interface PageSeek {
  video: string;
  second: number;
}

interface FrameVideoProps {
  shell: Shell;
  /** 哪一条收藏 */
  item: number;
  /** 哪一段视频（视频编号 wxv_…） */
  video: string;
  src: string;
  box: PageBox;
  /** 这段在资料库里叫什么、下没下（问后台回来的）；还没回、后台没记它是 null，就没有下载、导出那几项 */
  file: WechatVideo['file'];
  /** 导出时起的名字（不带 .mp4） */
  name: string;
  /** 点了时间要从哪一秒放；没点过是 null */
  from?: PageSeek | null;
  onError(): void;
}

export function FrameVideo({ shell, item, video, src, box, file, name, from = null, onError }: FrameVideoProps) {
  const place = { '--video-l': `${box.left}px`, '--video-t': `${box.top}px`, '--video-w': `${box.width}px`, '--video-h': `${box.height}px` };
  const one = file ? { item, name: file.name } : undefined;
  const [state, setState] = useFileState(shell, one, file?.state ?? 'remote');
  const root = useRef<HTMLDivElement>(null);
  const player = useRef<HTMLVideoElement>(null);
  const [startAt] = useState(from?.second ?? null);
  useEffect(() => {
    if (!from) return;
    root.current?.scrollIntoView({ block: 'center' });
    const video = player.current;
    // 还没读到视频（刚盖上）：startAt 管从哪起
    if (!video || video.readyState === 0) return;
    video.currentTime = from.second;
    // 系统不让自己放（没有点过页面）时停在那一秒，点播放从那里放
    void video.play().catch(() => {});
  }, [from]);
  const run = one && {
    download: () => {
      setState('pending');
      void downloadFile(shell, one, '视频');
    },
    remove: () =>
      void removeFile(shell, one, '视频').then((removed) => {
        if (removed) setState('remote');
      }),
    // 公众号的视频只有一档，几 p 写 0（后台不看它）
    exportTo: () => exportVideo(item, { file: one.name, lines: 0, name }),
  };
  return (
    // data-state：下没下（认得是哪个文件时才写），检查照它看；data-video：文字稿照它找这段视频
    <div ref={root} className="original-video" data-video={video} data-state={run ? state : undefined} style={place as CSSProperties}>
      <VideoPlayer
        src={src}
        video={player}
        startAt={startAt}
        autoPlay
        label="公众号视频"
        events={{ onError }}
        menu={run && (() => videoFileEntries(state, run, false))}
        onContextMenu={run && ((event) => addContextEntries(event, videoFileEntries(state, run, true)))}
      />
    </div>
  );
}
