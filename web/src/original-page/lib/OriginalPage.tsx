// 公众号文章的原版（公众号这条线第 03 张）：存下来的整页（剥掉外层的微信文章页）原样放进详情里的一个框。
// 框是单独一个来源（外框给的地址，himind://page/<编号>/原版.html），和窗口自己的网页不同源、碰不到它；原版自带的规定不许它跑程序。
// 框里 himind 自己那一小段（frame.ts，外框放进去的）说原版多高，框跟着一样高，详情整个一起滚；点微信的小部件时它说一声，
// 这里在浏览器里打开原文；点正文里的图时它说一声，这里换成资料库里同一张的地址，从那张在窗口里的位置放大出来看大图。框里点链接由外框交给浏览器打开（WebController 的 decidePolicyFor）。
// 焦点落进框里以后窗口听不到按键：这里告诉框里那一段哪几组键归窗口（shortcuts 的 pageOnlyKeys，键表改了再说一遍），
// 它交回来的键当成焦点在框上时在窗口里按的。在框里按 J 换了一篇，焦点自己回到窗口：详情每篇重新画（DetailPane 的 key），旧的框连同焦点一起没了。
// 原版下面那块 himind 信息（below，由详情交进来）和正文那一栏左右对齐：框里说正文那一栏在哪，照它摆；还没说之前照读的一组那么宽居中。
// 只在备份里的图（待定第 154 张）：告诉框里那一段哪几张，它占好位置说出在哪，这里在那儿盖替换图（LostImages）。
// 原版里公众号自己的视频（公众号这条线第 20 张）：框里说每段在哪、点了哪段，这里在那一块盖播放器放（FrameVideo）；
// 同时问后台取不取得到，取不到（或者放到一半出错）拿掉播放器，提示条说为什么，照原来那样在浏览器里打开原文。一次放一段，点另一段换过去。
// 后台回来还说这段在资料库里叫什么、下没下（第 23 张），交给播放器，「⋯」和右键菜单里的下载、导出、删除照它；
// 导出的名字照原版里的图导出时的起法，第几段照框里说的这一篇有几段视频数。
// 下面信息表「视频文字」里点了时间（seek，第 25 张）：放那一段、从那一秒起，播放器滚到眼前；那段已经在放就跳过去。
// 从搜索结果、从知识库的一句原话点开的（marks、quoted）：框里那一段标黄、说出在哪，这里放个记号给详情滚过去（useFrameMarks）。
// 只认自己这个框发来的话（event.source），别的一律不理。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import type { DetailBackup, Item, Shell, WechatVideo } from '../../bridge';
import { showToast } from '../../parts';
import { pageOnlyKeys, useKeymap } from '../../shortcuts';
import { saveName, viewImages, type ViewImage } from '../../viewer';
import { FrameVideo, type PageSeek } from './FrameVideo';
import { LostImages } from './LostImages';
import {
  pageBackup,
  pageKeys,
  parsePageMessage,
  type PageBox,
  type PageColumn,
  type PageImage,
  type PageLost,
  type PageVideo,
} from './pageMessages';
import { pressInWindow } from './pressInWindow';
import { useFrameMarks, type FrameMarking } from './useFrameMarks';
import './originalPage.css';

export interface OriginalPageProps extends FrameMarking {
  item: Item;
  shell: Shell;
  /** 点了微信的小部件：在浏览器里打开原文 */
  onOpen(): void;
  /** 原版上面那一行字（没有原版、只存了试读部分），没有要说的不给，就不占地方；左边和正文那一栏对齐 */
  above?: ReactNode;
  /** 原版下面那块（详情下面那一块 himind 信息），和正文那一栏左右对齐 */
  below?: ReactNode;
  /** 只在备份里的图（待定第 154 张）：框里这几张打不开时占位，上面盖替换图和「从备份恢复」；都在本机是 null */
  backup?: DetailBackup | null;
  /** 其中原版里写着原地址的是哪个地址（名字 → 原地址，后台的 SavedArticle.links） */
  links?: Readonly<Record<string, string>>;
  /** 信息表「视频文字」里点了时间（第 25 张）：每点一回是新的一份，同一处再点也算 */
  seek?: PageSeek | null;
}

const NO_LINKS: Readonly<Record<string, string>> = {};

export function OriginalPage({ item, shell, onOpen, above, below, backup = null, links = NO_LINKS, seek = null, marks, quoted }: OriginalPageProps) {
  const frame = useRef<HTMLIFrameElement>(null);
  const marking = useFrameMarks(frame, { marks, quoted });
  // 框里说了多高才知道；还没说之前先占一屏，免得详情一打开是一小条
  const [height, setHeight] = useState<number | null>(null);
  const [column, setColumn] = useState<PageColumn | null>(null);
  const [background, setBackground] = useState<string | null>(null);
  const [lost, setLost] = useState<PageLost[]>([]);
  const [videos, setVideos] = useState<PageVideo[]>([]);
  const [playing, setPlaying] = useState<string | null>(null);
  // 问后台回来的：放着的那段在资料库里叫什么、下没下（换一段以前回的不算）
  const [told, setTold] = useState<{ video: string; file: WechatVideo['file'] } | null>(null);
  // 点了时间要从哪一秒放（只给放着的那一段）
  const [from, setFrom] = useState<PageSeek | null>(null);
  const keymap = useKeymap();
  const keys = useMemo(() => pageOnlyKeys(keymap), [keymap]);
  const names = useMemo(() => backup?.images ?? [], [backup]);
  const latest = useRef({ item, shell, onOpen, keys, names, links, playing });
  latest.current = { item, shell, onOpen, keys, names, links, playing };
  // 放不了（问后台说取不到、播放器出错）：只管还在放的那一段，同一段只说一回
  const failVideo = (video: string, reason: string) => {
    if (latest.current.playing !== video) return;
    latest.current.playing = null;
    setPlaying(null);
    showToast(`视频放不了：${reason}，已在浏览器中打开原文`, { icon: 'alert' });
    latest.current.onOpen();
  };
  const playVideo = (video: string) => {
    if (latest.current.playing === video) return;
    latest.current.playing = video;
    setPlaying(video);
    void latest.current.shell.wechatVideo(latest.current.item.id, video).then((result) => {
      if (!result.ok) failVideo(video, result.message);
      else if (latest.current.playing === video) setTold({ video, file: result.value.file });
    });
  };
  // 框里那一段一说原版多高就说明它在听了（换一篇时框重新载入，也会再说）：每回都告诉它哪几组键归窗口、哪几张图只在备份里
  const tellKeys = () => {
    frame.current?.contentWindow?.postMessage(pageKeys(latest.current.keys), '*');
    frame.current?.contentWindow?.postMessage(pageBackup(latest.current.names, latest.current.links), '*');
  };

  useEffect(() => {
    const listen = (event: MessageEvent) => {
      if (!frame.current || event.source !== frame.current.contentWindow) return;
      const message = parsePageMessage(event.data);
      if (message?.kind === 'height') {
        setHeight(message.height);
        setColumn(message.column);
        setBackground(message.background);
        tellKeys();
        marking.tell();
      } else if (message?.kind === 'open') latest.current.onOpen();
      else if (message?.kind === 'image') viewFrameImages(frame.current, message, latest.current);
      else if (message?.kind === 'key') pressInWindow(frame.current, message.press);
      else if (message?.kind === 'lost') setLost(message.lost);
      else if (message?.kind === 'marked') marking.hear(message);
      else if (message?.kind === 'videos') setVideos(message.videos);
      else if (message?.kind === 'video') {
        // 在原版里点了视频：从头放，不照上回点时间的那一秒
        setFrom(null);
        playVideo(message.video);
      }
    };
    window.addEventListener('message', listen);
    return () => window.removeEventListener('message', listen);
  }, []);

  useEffect(tellKeys, [keys, names, links]);
  useEffect(() => {
    if (!seek) return;
    setFrom(seek);
    playVideo(seek.video);
  }, [seek]);
  useLayoutEffect(() => paint(frame.current, background), [background]);

  const playingBox = videos.find((one) => one.video === playing)?.box ?? null;
  const playingAt = videos.findIndex((one) => one.video === playing);
  const videoName = saveName(item.authorHandle, item.publishedAt, playingAt + 1, videos.length, '视频');
  const place = column ? ({ '--page-col-l': `${column.left}px`, '--page-col-w': `${column.width}px` } as CSSProperties) : undefined;
  return (
    <>
      {above && (
        <div className="original-above" data-placed={column ? '' : undefined} style={place}>
          {above}
        </div>
      )}
      <div key="page" className="original-frame">
        <iframe
          ref={frame}
          className="original-page"
          src={shell.pageAddress(item.id)}
          title={item.article?.title ?? item.lead}
          data-sized={height === null ? undefined : ''}
          style={height === null ? undefined : ({ '--page-h': `${height}px` } as CSSProperties)}
        />
        <LostImages item={item.id} backup={backup} lost={lost} />
        {marking.spot()}
        {playingBox && playing && (
          <FrameVideo
            key={playing}
            shell={shell}
            item={item.id}
            video={playing}
            src={shell.wechatVideoAddress(item.id, playing)}
            box={playingBox}
            file={told?.video === playing ? told.file : null}
            name={videoName}
            from={from?.video === playing ? from : null}
            onError={() => failVideo(playing, '没取到视频数据')}
          />
        )}
      </div>
      {below && (
        <div className="original-below" data-placed={column ? '' : undefined} style={place}>
          {below}
        </div>
      )}
    </>
  );
}

/** 铺满：整个详情（连工具栏那一条的毛玻璃）换成这一篇标题背后的颜色；没有、太深的照窗口的纸。拿掉原版时换回来 */
function paint(at: HTMLElement | null, color: string | null) {
  const pane = at?.closest<HTMLElement>('.detail-pane');
  if (!pane || !color) return;
  for (const name of ['--page-bg', '--paper-layer']) pane.style.setProperty(name, color);
  return () => ['--page-bg', '--paper-layer'].forEach((name) => pane.style.removeProperty(name));
}

/** 点了原版里的图：换成资料库里同一张的地址（有一张不是这一篇存下的就整句不理），从点的那张在窗口里的位置放大出来 */
function viewFrameImages(frame: HTMLIFrameElement, at: { images: PageImage[]; index: number; box: PageBox }, { item, shell }: { item: Item; shell: Shell }) {
  const files = at.images.map((one) => shell.pageImage(item.id, one.src));
  if (files.some((one) => one === null)) return;
  const name = (k: number) => saveName(item.authorHandle, item.publishedAt, k + 1, at.images.length);
  const images: ViewImage[] = at.images.map((one, k) => ({ src: files[k]!, width: one.width, height: one.height, name: name(k) }));
  const place = frame.getBoundingClientRect();
  viewImages(images, at.index, { left: place.left + at.box.left, top: place.top + at.box.top, width: at.box.width, height: at.box.height });
}
