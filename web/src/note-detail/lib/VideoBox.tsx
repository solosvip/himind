// 图文详情里放视频的那一格：视频笔记停在顶上的那块（NoteVideo）、多张图里夹着的一张（SlideVideo）共用。大小照外面那一层，自己铺满。
// 用 himind 自己的播放器（player 模块，推文、视频详情也是它）：没开始放时露封面，点画面任何地方放起来。
// 详情还没要到（不知道放哪个地址）时先露封面和正中的播放圆，样子和播放器没开始放时一样。
// 下载、删除已下载的、导出（对齐公众号原版里的视频，FrameVideo）：「⋯」和右键菜单里；只记了一档，不分清晰度。
// 下好了后台说这一条变了，详情重要一遍，地址换成本机那份，播放器接着放到的地方放。
// 放不出来（待定第 163 张，照推文详情的视频那一格）：原网站的换成「原视频已不可访问」；本机的打不开、只在备份里的写「本机文件已丢失」，
// 字下面一颗「从备份恢复」；右键里也多这一项。本机的打不开、备份里也没有照旧是播放器。
import { useState } from 'react';
import type { NoteImage, NoteVideo, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { downloadFile, exportVideo, removeFile, restoreEntries, useFileState, videoFileEntries } from '../../media-files';
import { addContextEntries, Picture } from '../../parts';
import { VideoPlayer } from '../../player';
import { lostLabel, restoreAction, type NoteRestore } from './noteLost';

export interface VideoBoxProps {
  shell: Shell;
  /** 哪一条收藏 */
  item: number;
  /** null：还不知道放哪个地址，或者还没翻到它 */
  video: NoteVideo | null;
  /** 封面 */
  cover: NoteImage | null;
  /** 各平台的颜色（和轮播的小点一样） */
  tone: string;
  /** 读屏念的名字 */
  label: string;
  /** 导出时起的名字（不带 .mp4） */
  name: string;
  /** 只在备份里的那几个文件（和 item 是同一条） */
  restore: NoteRestore;
}

export function VideoBox({ shell, item, video, cover, tone, label, name, restore }: VideoBoxProps) {
  const poster = <Picture src={cover?.src ?? null} edge={false} />;
  // 放不出来的是哪个地址：地址换了（下好了、取回来了）照新的重来
  const [broken, setBroken] = useState<string | null>(null);
  const files = { video: video?.file, image: cover?.file };
  const action = restoreAction(restore, files);
  const lost = video && (video.state === 'gone' || broken === video.src) ? lostLabel('video', video, action !== null, restore.backup?.damaged) : undefined;
  const one = video ? { item, name: video.file } : undefined;
  const [state, setState] = useFileState(shell, one, video?.state ?? 'remote');
  const run = one && {
    download: () => {
      setState('pending');
      void downloadFile(shell, one, '视频');
    },
    remove: () =>
      void removeFile(shell, one, '视频').then((removed) => {
        if (removed) setState('remote');
      }),
    // 只记了一档，几 p 写 0（后台不看它）
    exportTo: () => exportVideo(item, { file: one.name, lines: 0, name }),
  };
  // data-state：下没下，检查照它看
  return (
    <div className="note-video" data-tone={tone} data-state={run ? state : undefined}>
      {lost ? (
        <Picture src={null} lostLabel={lost} action={action} />
      ) : video && run ? (
        <VideoPlayer
          src={video.src}
          poster={poster}
          label={label}
          menu={() => videoFileEntries(state, run, false)}
          events={{ onError: () => setBroken(video.src) }}
          onContextMenu={(event) => addContextEntries(event, [...restoreEntries(item, files), ...videoFileEntries(state, run, true)])}
        />
      ) : (
        <div className="player">
          <div className="player-poster">{poster}</div>
          <span className="player-start" data-cover="" aria-hidden="true">
            <span className="player-start-mark">
              <Icon name="play" size="lg" />
            </span>
          </span>
        </div>
      )}
    </div>
  );
}
