// 普通网页的原版（网页这条线第 03 张）：存下来的整页放进详情里的一个框，和公众号的原版一样是另一个来源（docs/adr/0016），碰不到窗口和资料库。
// 框横跨整个详情（铺满窗口时网页照整个窗口那么宽排），里面那一段（webPage.ts）说它多高、要多宽：
//   - 一样高：详情整个一起滚；
//   - 比详情宽的（老网站不会自己变窄）：框照它要的宽排，整个缩小到放得下，不切掉右边。
// 量好之前那一会儿框要变几回高（量哪些东西跟着屏幕走），先不露出来；里面那一段没说话（没打包）时到点也露出来。
// 焦点在框里时按的键照样交给窗口（和公众号原版一样）；点了没存片源的视频，在浏览器里打开原网页。
// 只在备份里的图（第 06 张）：告诉框里那一段哪几张，它占好位置说出在哪，这里在那儿盖替换图和「从备份恢复」（LostImages，和公众号原版一个零件）；
// 框整个缩小着的时候（老网站），位置照缩小的比例算，按钮本身不缩。
// 从搜索结果、从知识库的一句原话点开的（marks、quoted）：和公众号原版一样标黄、滚过去（useFrameMarks）。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import type { DetailBackup, Item, Shell } from '../../bridge';
import { pageOnlyKeys, useKeymap } from '../../shortcuts';
import { LostImages } from './LostImages';
import { pageBackup, pageKeys, parsePageMessage, type PageBox, type PageLost } from './pageMessages';
import { pressInWindow } from './pressInWindow';
import { useFrameMarks, type FrameMarking } from './useFrameMarks';
import './originalPage.css';

export interface WebOriginalProps extends FrameMarking {
  item: Item;
  shell: Shell;
  /** 点了网页里的视频：在浏览器里打开原网页 */
  onOpen(): void;
  /** 只在备份里的图（原版里的那几样在 pages 里）；都在本机是 null */
  backup?: DetailBackup | null;
  /** 网页下面那一行「图片文字」 */
  below?: ReactNode;
}

/** 里面那一段一直没说多高：等这么久就照一屏高露出来 */
const SHOW_ANYWAY_MS = 3000;

export function WebOriginal({ item, shell, onOpen, backup = null, below, marks, quoted }: WebOriginalProps) {
  const box = useRef<HTMLDivElement>(null);
  const frame = useRef<HTMLIFrameElement>(null);
  const marking = useFrameMarks(frame, { marks, quoted });
  const [room, setRoom] = useState(0);
  const [needed, setNeeded] = useState(0);
  // 量的那一会儿框排成多高；量完是 null，照 height
  const [screen, setScreen] = useState<number | null>(null);
  const [height, setHeight] = useState<number | null>(null);
  const [shown, setShown] = useState(false);
  const [lost, setLost] = useState<PageLost[]>([]);
  const keymap = useKeymap();
  const keys = useMemo(() => pageOnlyKeys(keymap), [keymap]);
  const names = useMemo(() => backup?.pages ?? [], [backup]);
  const latest = useRef({ onOpen, keys, names });
  latest.current = { onOpen, keys, names };
  // 里面那一段一说多高就说明它在听了：告诉它哪几组键归窗口、哪几张图只在备份里
  const tellKeys = () => {
    frame.current?.contentWindow?.postMessage(pageKeys(latest.current.keys), '*');
    frame.current?.contentWindow?.postMessage(pageBackup(latest.current.names), '*');
  };

  useLayoutEffect(() => {
    const at = box.current!;
    const measure = () => setRoom(at.clientWidth);
    measure();
    const watch = new ResizeObserver(measure);
    watch.observe(at);
    return () => watch.disconnect();
  }, []);

  useEffect(() => {
    const listen = (event: MessageEvent) => {
      if (!frame.current || event.source !== frame.current.contentWindow) return;
      const message = parsePageMessage(event.data);
      if (message?.kind === 'screen') setScreen(message.height);
      else if (message?.kind === 'width') setNeeded(message.width);
      else if (message?.kind === 'height') {
        setScreen(null);
        setHeight(message.height);
        setShown(true);
        tellKeys();
        marking.tell();
      } else if (message?.kind === 'lost') setLost(message.lost);
      else if (message?.kind === 'marked') marking.hear(message);
      else if (message?.kind === 'open') latest.current.onOpen();
      else if (message?.kind === 'key') pressInWindow(frame.current, message.press);
    };
    window.addEventListener('message', listen);
    const timer = setTimeout(() => setShown(true), SHOW_ANYWAY_MS);
    return () => {
      window.removeEventListener('message', listen);
      clearTimeout(timer);
    };
  }, []);
  useEffect(() => void tellKeys(), [keys, names]);

  const wide = Math.max(room, needed);
  const vars: Record<string, string> = {};
  const scale = needed > room && room > 0 ? room / wide : 1;
  if (scale < 1) Object.assign(vars, { '--web-w': `${wide}px`, '--web-scale': `${scale}` });
  // 框整个缩小着时，替换图的位置跟着缩小的比例算
  const scaled = (at: PageBox): PageBox => ({ left: at.left * scale, top: at.top * scale, width: at.width * scale, height: at.height * scale });
  const placed = lost.map(({ name, box: at }) => ({ name, box: scaled(at) }));
  const tall = screen ?? height;
  if (tall !== null) vars['--web-h'] = `${tall}px`;
  // 量的那一会儿外面这一层不跟着变高，滚动条不来回跳
  if (height !== null) vars['--web-room'] = `${height}px`;
  const page = (
    <div ref={box} className="web-original" data-shown={shown ? '' : undefined} style={vars as CSSProperties}>
      <iframe ref={frame} className="web-original-page" src={shell.pageAddress(item.id)} title={item.article?.title ?? item.lead} />
      <LostImages item={item.id} backup={backup} lost={placed} />
      {marking.spot(scale)}
    </div>
  );
  return (
    <>
      {page}
      {below && shown && <div className="original-below">{below}</div>}
    </>
  );
}
