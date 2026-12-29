// 「更换图片」的小面板（提示词第 13 张）：原文里的图一排排摆着，拼图切开的每一格也在里面，正用着的那张一圈强调色。
// 点一张就换上，换好了自己关；没换成的圈退回去。连着点几张，照后点的。↑ ↓ ← → 挪，↩ 换上。图多的在里面滚，一打开就停在正用着的那一排。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type KeyboardEvent, type UIEvent } from 'react';
import type { PictureChoice, PromptKind, PromptPictures } from '../../bridge';
import { photoStep } from '../../long-list';
import { Picture, StatusDot, tokenPx } from '../../parts';
import { cropOf, swapRows, type SwapRoom } from './swapRows';
import { choiceNames, markOf, swapNote } from './swapWords';
import './swapPanel.css';

export interface SwapPanelProps {
  /** 在做什么：和菜单里那一项一样 */
  title: string;
  /** 是哪一条提示词 */
  name: string;
  kind: PromptKind;
  /** 还没要来的先写「正在读取」 */
  first: PromptPictures | undefined;
  /** 没要到的是 null：说过了，关上就行 */
  asked: Promise<PromptPictures | null>;
  /** 换上了回 true；没换成的已经说过了 */
  onPick(to: PictureChoice): Promise<boolean>;
  close(): void;
}

const KEYS: Record<string, 'left' | 'right' | 'up' | 'down'> = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down' };

export function SwapPanel({ title, name, kind, first, asked, onPick, close }: SwapPanelProps) {
  const [pictures, setPictures] = useState(first), [room] = useState(roomFor);
  useEffect(() => {
    let live = true;
    void asked.then((got) => live && (got ? setPictures(got) : close()));
    return () => void (live = false);
  }, [asked, close]);
  const note = pictures && swapNote(pictures, kind);
  return (
    <div className="swap-panel" data-late={!first || undefined}>
      <div className="swap-panel-h">
        {title}
        <span>{name}</span>
      </div>
      {!pictures && (
        <p className="swap-panel-wait" role="status" style={{ width: room.width, height: room.height }}>
          <StatusDot state="running" />
          正在读取原文中的图片
        </p>
      )}
      {pictures && pictures.choices.length > 0 && <Choices {...{ room, onPick, close }} choices={pictures.choices} />}
      {note && <p className="swap-panel-note">{note}</p>}
    </div>
  );
}

function Choices({ choices, room, onPick, close }: Pick<SwapPanelProps, 'onPick' | 'close'> & { choices: readonly PictureChoice[]; room: SwapRoom }) {
  const wall = useMemo(() => swapRows(choices, room), [choices, room]), names = useMemo(() => choiceNames(choices), [choices]);
  /** 换上了的是哪张；点了、后台还没回话的是哪张 */
  const [worn, setWorn] = useState(() => choices.findIndex((one) => one.current)), [picked, setPicked] = useState<number | null>(null);
  const [at, setAt] = useState(Math.max(0, worn)), [top, setTop] = useState(0), last = useRef(0);
  const box = useRef<HTMLDivElement>(null), ringed = picked ?? worn;
  const cell = (index: number) => box.current!.querySelectorAll<HTMLElement>('.swap-cell')[index]!;

  // 停在正用着的那一排：上下都看得见别的
  useLayoutEffect(() => {
    const { y, h } = wall.boxes[at]!, el = box.current!;
    el.scrollTop = y + h / 2 - el.clientHeight / 2;
    setTop(el.scrollTop);
  }, []);
  // 面板摆好、看得见了才聚焦得上
  useEffect(() => cell(at).focus({ preventScroll: true }), []);

  const pick = async (index: number) => {
    if (index === ringed) return picked === null ? close() : undefined;
    const mine = ++last.current;
    setPicked(index);
    const done = await onPick(choices[index]!);
    if (done) setWorn(index);
    if (mine !== last.current) return;
    if (done) close();
    else setPicked(null);
  };
  const onKeyDown = (event: KeyboardEvent) => {
    const way = KEYS[event.key];
    if (!way || event.metaKey || event.ctrlKey || event.altKey) return;
    event.preventDefault();
    const to = photoStep(wall, at, way);
    if (to === null) return;
    setAt(to);
    cell(to).focus({ preventScroll: true });
    cell(to).scrollIntoView({ block: 'nearest' });
  };
  // 长图一张好几十兆，只画露着的和上下半屏里的
  const onScroll = ({ currentTarget: el }: UIEvent<HTMLElement>) => Math.abs(el.scrollTop - top) > room.least / 2 && setTop(el.scrollTop);
  return (
    <div ref={box} className="swap-list part-fade-y" style={{ width: wall.width, maxHeight: room.height }} onScroll={onScroll} onKeyDown={onKeyDown}>
      <div className="swap-wall" style={{ height: wall.height }}>
        {choices.map((one, index) => {
          const { x, y, w, h } = wall.boxes[index]!, seen = y + h > top - room.height / 2 && y < top + room.height * 1.5, mark = markOf(one, choices);
          return (
            <button key={index} type="button" className="swap-cell" aria-label={names[index]} aria-pressed={index === ringed} tabIndex={index === at ? 0 : -1}
              style={{ left: x, top: y, width: w, height: h }} onFocus={() => setAt(index)} onClick={() => void pick(index)}>
              <span className="swap-cell-in">{seen && <Face choice={one} wide={w} high={h} />}</span>
              {mark && <span className="swap-mark">{mark}</span>}
            </button>
          );
        })}
      </div>
    </div>
  );
}

/** 从整张上裁出这一格。视频没有封面的，画它自己开头那一帧：只读到头、不跳一下，苹果的内核什么都不画 */
function Face({ choice, wide, high }: { choice: PictureChoice; wide: number; high: number }) {
  const { src, bare } = choice, { x, y, width, height } = cropOf(choice, wide, high);
  // 指着时从露着的这一块正中放大
  const style = { left: -x, top: -y, width, height, transformOrigin: `${x + wide / 2}px ${y + high / 2}px` };
  if (!bare) return <Picture src={src} edge={false} style={style} />;
  return (
    <video src={src} preload="metadata" muted playsInline tabIndex={-1} style={style}
      onLoadedMetadata={({ currentTarget: video }) => void (video.currentTime = 0.1)} />
  );
}

/** 面板连它外面的空都在窗口里：图那一块最宽、最高能到多少 */
function roomFor(): SwapRoom {
  const { clientWidth, clientHeight } = document.documentElement, outside = 2 * (tokenPx('--sp-12') + tokenPx('--sp-8'));
  return {
    width: Math.min(tokenPx('--prompt-swap-w'), clientWidth - outside),
    height: Math.min(tokenPx('--prompt-swap-h'), clientHeight - outside - tokenPx('--prompt-swap-rest')),
    least: tokenPx('--prompt-swap-least'), most: tokenPx('--prompt-swap-most'), gap: tokenPx('--sp-6'),
  };
}
