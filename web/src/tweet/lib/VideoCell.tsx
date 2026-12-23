// 推文里的一个视频（媒体下载第 03 张，规格用户故事 43～46；待定第 26 张换成自己的播放器）：详情里、列表里都用它。
// 封面是下好的（或原网站的）那张；存好了放本机那份，没下的放原网站给的那档（在线放）；
// 原网站拿不来了换成白底灰字「原视频已不可访问」，点了去 X 上看。
// 播放器的「⋯」里是播放速度、清晰度、下载视频、导出视频（下载与导出第 04 张）、删除已下载的视频（存好了才有，第 03 张）、在 X 上查看（videoMenu）。
// 换清晰度只管这一回怎么放，不动存着的那份；
// 在线放的那档放不出来，退回原来那份、说一声。
// 视频上点右键，详情那一层出这一条的菜单，最前面多「下载视频 ▸」「导出视频 ▸」（下一级是同样的各档，待定第 48 张）和「删除已下载的视频」。
// 在下、没下成，写在控制栏上面（没开始放时写在时长那里）。正放着的时候下好了不马上换地址，停下来再换，换了接着从停下的地方放。
// 从按意思搜的结果点开的（start，搜索第 07 张）：放之前先停在命中的那一秒，点播放从那里放。
import { useEffect, useRef, useState, type ReactNode } from 'react';
import type { DetailVideo } from '../../bridge';
import { videoRemoveEntries } from '../../media-files';
import { addContextEntries, Button, LOCAL_LOST_LABEL, Picture, showToast, unavailableLabel, type MenuEntry } from '../../parts';
import { VideoPlayer } from '../../player';
import { fromSite } from './lost';
import type { StackShown } from './MediaStack';
import { currentLines, qualityEntries, qualityName, qualitySrc, videoEntries, videoNote } from './videoMenu';

/** 详情给视频的动作：另下一档、导出一档、删除已下载的（file 是 视频/ 里的文件名） */
export interface VideoActions {
  download(file: string, lines: number): void;
  export(file: string, lines: number): void;
  remove(file: string): void;
}

export function VideoCell({
  one,
  video,
  actions,
  onOpen,
  start = null,
  inList = false,
  restore,
}: {
  one: Pick<StackShown, 'src' | 'link'>;
  video: DetailVideo;
  actions?: VideoActions;
  /** 打开一个网址（在 X 上查看）；列表里没有 */
  onOpen?(url: string): void;
  /** 从第几秒放（搜索结果点开的）；只在第一次读到视频长度时跳一回 */
  start?: number | null;
  /** 列表里点了播放才画的：一画出来就放，不接键盘 */
  inList?: boolean;
  /** 只在备份里的（备份整理第 10 张）：替换图上那一行（不在备份里是 null）、右键多的那一项 */
  restore?: { action: ReactNode | null; entries(): readonly MenuEntry[] };
}) {
  const player = useRef<HTMLVideoElement>(null);
  // 换清晰度挑的那一档；没挑过是 null，跟着现在这份走
  const [picked, setPicked] = useState<number | null>(null);
  const lines = picked ?? currentLines(video);
  const wanted = qualitySrc(video, lines);
  const [src, setSrc] = useState(wanted);
  const [broken, setBroken] = useState<string | null>(null);
  // 下好了、换了一档：没在放就马上换；正放着等停下来（onPause）再换
  const latest = useRef(wanted);
  latest.current = wanted;
  const swap = () => setSrc(latest.current);
  useEffect(() => {
    if (player.current?.paused !== false) swap();
  }, [wanted]);
  const link = one.link;
  // 原网站的拿不来了（本机的打不开照旧，和图片一样露浅灰底）；后台记着拿不到了的直接画
  const action = restore?.action ?? null;
  if (video.state === 'gone' || src === null || (broken === src && fromSite(src))) return <Lost link={link} onOpen={onOpen} action={action} />;
  // 本机的打不开、备份里还有：也画替换图，好点「从备份恢复」
  if (broken === src && action) return <Lost link={link} onOpen={onOpen} action={action} label={LOCAL_LOST_LABEL} />;
  const download = actions && ((to: number) => actions.download(video.file, to));
  const exportTo = actions && ((to: number) => actions.export(video.file, to));
  const remove = actions && (() => actions.remove(video.file));
  return (
    <VideoPlayer
      src={src}
      startAt={start}
      poster={<Picture src={one.src} edge={false} />}
      from={inList ? 'button' : 'anywhere'}
      autoPlay={inList}
      note={videoNote(video)}
      file={video.file}
      video={player}
      menu={() =>
        videoEntries(video, {
          playing: {
            lines,
            pick: (to) => {
              setPicked(to);
              setSrc(qualitySrc(video, to));
            },
          },
          download,
          exportTo,
          remove,
          link: onOpen ? link : null,
          openLink: (url) => onOpen?.(url),
        })
      }
      events={{
        onPause: swap,
        onError: () => {
          if (picked === null) return setBroken(src);
          showToast(`无法在线播放 ${qualityName({ lines: picked })}`, { icon: 'alert' });
          setPicked(null);
          setSrc(video.src);
        },
      }}
      onContextMenu={(event) => {
        const files =
          download && exportTo && video.qualities.length > 0
            ? [
                { label: '下载视频', icon: 'download', submenu: qualityEntries(video, download) } as const,
                { label: '导出视频', icon: 'export', submenu: qualityEntries(video, exportTo, false) } as const,
              ]
            : [];
        const extra = [...(restore?.entries() ?? []), ...files, ...(remove ? videoRemoveEntries(video.state, remove, true) : [])];
        if (extra.length > 0) addContextEntries(event, extra);
      }}
    />
  );
}

interface LostProps {
  link: string | null;
  onOpen?(url: string): void;
  action: ReactNode;
  label?: string;
}

/** 拿不到的视频：白底灰字的替换图，没有播放标记；有 X 上的地址就整块点了去 X 上看。
 * 备份里还有的（action）不再整块去 X：替换图上「从备份恢复」和「在 X 上查看」并排 */
function Lost({ link, onOpen, action, label = unavailableLabel('video') }: LostProps) {
  const picture = <Picture src={null} edge={false} lostLabel={label} action={action} />;
  return link && onOpen && !action ? <WatchOnX link={link} onOpen={onOpen}>{picture}</WatchOnX> : picture;
}

/** 替换图上那一行里的「在 X 上查看」（备份里还有的视频，整块不再是去 X 的链接） */
export function WatchButton({ link, onOpen }: { link: string; onOpen(url: string): void }) {
  return (
    <Button size="sm" variant="plain" onClick={() => onOpen(link)}>
      在 X 上查看
    </Button>
  );
}

/** 整块点了去 X 上看这段视频（引用里的视频、拿不到的视频） */
export function WatchOnX({ link, onOpen, children }: { link: string; onOpen(url: string): void; children: ReactNode }) {
  return (
    <a
      className="tw-video part-focus"
      href={link}
      title="在 X 上查看此视频"
      aria-label="在 X 上查看此视频"
      onClick={(event) => {
        event.preventDefault();
        event.stopPropagation();
        onOpen(link);
      }}
    >
      {children}
    </a>
  );
}
