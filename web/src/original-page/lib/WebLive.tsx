// 会动的网页（网页这条线第 09 张）：存下的源代码放进详情里的一个框，一打开就自己动，能点能暂停，断网也一样。
// 框的地址是单独一个来源（himind-live://，外框的 LiveScheme），碰不到窗口和资料库，也连不了网；放不好的网页后台试放时就退回定格的原版，不会到这里。
// 和定格的原版（WebOriginal）不一样：框一直和详情看得见的那块一样高，在框里自己滚。会动的网页照屏幕多高排画面，框跟着内容变高会越撑越高。
// 滚到头接着滚，下面是 himind 信息。焦点在框里时，网页自己没用掉的键照样交给窗口。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import type { Item, Shell } from '../../bridge';
import { pageOnlyKeys, useKeymap } from '../../shortcuts';
import { pageKeys, parsePageMessage } from './pageMessages';
import { pressInWindow } from './pressInWindow';
import './originalPage.css';

export interface WebLiveProps {
  item: Item;
  shell: Shell;
  /** 从哪个地址放（SavedPage.live） */
  address: string;
  /** 下面那块（himind 信息） */
  below?: ReactNode;
}

export function WebLive({ item, shell, address, below }: WebLiveProps) {
  const box = useRef<HTMLDivElement>(null);
  const frame = useRef<HTMLIFrameElement>(null);
  const [tall, setTall] = useState<number | null>(null);
  const keymap = useKeymap();
  const keys = useMemo(() => pageOnlyKeys(keymap), [keymap]);
  const latest = useRef(keys);
  latest.current = keys;
  const tellKeys = () => frame.current?.contentWindow?.postMessage(pageKeys(latest.current), '*');

  useLayoutEffect(() => {
    const scroller = box.current!.closest('.scroller');
    if (!scroller) return;
    // 工具栏浮在详情上面，框从它下面开始
    const measure = () => {
      const top = box.current!.getBoundingClientRect().top - scroller.getBoundingClientRect().top;
      setTall(scroller.clientHeight - (top + scroller.scrollTop));
    };
    measure();
    const watch = new ResizeObserver(measure);
    watch.observe(scroller);
    return () => watch.disconnect();
  }, []);

  useEffect(() => {
    const listen = (event: MessageEvent) => {
      if (!frame.current || event.source !== frame.current.contentWindow) return;
      const message = parsePageMessage(event.data);
      if (message?.kind === 'height') tellKeys();
      else if (message?.kind === 'key') pressInWindow(frame.current, message.press);
    };
    window.addEventListener('message', listen);
    return () => window.removeEventListener('message', listen);
  }, []);
  useEffect(() => void tellKeys(), [keys]);

  return (
    <>
      <div ref={box} className="web-live" style={(tall === null ? {} : { '--web-live-h': `${tall}px` }) as CSSProperties}>
        {/* 只放行这几样：跑程序、用自己那个来源、点了链接开新窗口（外框交给浏览器）；弹对话框、把整个窗口带走的都不许 */}
        <iframe
          ref={frame}
          className="web-live-page"
          src={shell.liveAddress(address)}
          sandbox="allow-scripts allow-same-origin allow-popups"
          title={item.article?.title ?? item.lead}
        />
      </div>
      {below && <div className="original-below">{below}</div>}
    </>
  );
}
