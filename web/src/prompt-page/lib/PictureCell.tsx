// 墙上的一张图。平时没有字；指着它停一小会儿，画面往上抬一截，露出背后纸上的名字和复制；指到那一行，再往上抬，提示词露出来。
// 点名字那一行（连同露出来的字）复制，点画面在下面展开。一条里有几张图的，左右划就看别的。正在搜时每张都抬着，露出搜到的那两行。
// 没有配图的：一张纸，字直接露着，点字展开、点名字复制。
// 路过不算指着；页面自己在滚、在展开时从鼠标底下经过的也不算（busy）。背后的字抬起来才画：平时看不见，几十格都画会拖慢滚动。
import { memo, useEffect, useLayoutEffect, useRef, useState, type MouseEvent, type PointerEvent } from 'react';
import type { Prompt } from '../../bridge';
import { Picture, unavailableLabel } from '../../parts';
import { hitsIn, leadIn, type Fills } from '../../prompts';
import { Copied, useCopied } from './Copied';
import { shotsOf } from './pictureRows';
import { Hits, PromptWords } from './PromptWords';
import { px } from './sizes';
import { sweep } from './sweep';
import './promptWords.css';
import './pictureCell.css';

/** 停多久才抬、才再抬；移开多久落回去 */
const PEEK_MS = 110, READ_MS = 130, BACK_MS = 120, LEAVE_MS = 60;
/** 搜到的露两行多高；背后最多写这么多字，再多也看不见；够宽的分两栏 */
const FOUND = 52, MOST = 900, TWO = 600;

type Up = '' | 'name' | 'words';

export interface PictureCellProps {
  prompt: Prompt;
  width: number;
  height: number;
  terms: readonly string[];
  fills: Fills | undefined;
  /** 画面在展开的那块里：这一格空着；缩回来时先是第几张 */
  out: boolean;
  face: number;
  busy(): boolean;
  onOpen(prompt: Prompt, face: number, keyed: boolean): void;
  onCopy(prompt: Prompt): void;
}

export const PictureCell = memo(function PictureCell({ prompt, width, height, terms, fills, out, face, busy, onOpen, onCopy }: PictureCellProps) {
  const shots = shotsOf(prompt), bare = shots.length === 0, finding = terms.length > 0, foot = px('--prompt-foot');
  const [up, setUp] = useState<Up>(''), [drawn, setDrawn] = useState(false), [at, setAt] = useState(0), [said, say] = useCopied();
  const words = useRef<HTMLSpanElement>(null), run = useRef<HTMLSpanElement>(null), timer = useRef(0), waiting = useRef(false);
  const hit = finding ? hitsIn(prompt.text, terms)[0] : undefined, from = hit ? leadIn(prompt.text, hit[0]) : 0;

  // 抬多高：刚好露出这些字；字多的抬到三分之二，底下淡出
  const most = Math.round(Math.min(height - foot, Math.max(Math.min(148, height - 28), height * 0.66)));
  const [fit, setFit] = useState({ rise: foot, more: false });
  useLayoutEffect(() => {
    const el = words.current;
    if (!el || finding || bare) return;
    el.dataset.measure = '';
    const need = el.offsetHeight + foot + 8;
    delete el.dataset.measure;
    setFit({ rise: Math.min(most, need), more: need > most });
  }, [drawn, finding, bare, most, width, prompt, fills]);
  const rise = finding ? foot + (hit ? FOUND : 0) : fit.rise;

  const to = (next: Up, wait: number) => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => {
      waiting.current = false;
      setUp(next);
    }, wait);
  };
  useEffect(() => () => window.clearTimeout(timer.current), []);
  // 展开了：缩回来的时候是落好的
  useEffect(() => {
    if (!out) return;
    window.clearTimeout(timer.current);
    waiting.current = false;
    setUp('');
    setAt(0);
  }, [out]);

  const peek = () => {
    if (up || waiting.current || busy()) return;
    waiting.current = true;
    setDrawn(true);
    to('name', PEEK_MS);
  };
  const leave = () => {
    waiting.current = false;
    setAt(0);
    to('', LEAVE_MS);
  };
  const look = (event: PointerEvent<HTMLElement>) => {
    const { left, width: wide } = event.currentTarget.getBoundingClientRect();
    setAt(Math.min(shots.length - 1, Math.max(0, Math.floor(((event.clientX - left) / wide) * shots.length))));
  };
  const open = (event: MouseEvent) => onOpen(prompt, at, event.detail === 0);
  const copy = () => {
    onCopy(prompt);
    sweep([run.current]);
    say();
  };

  const shown = out ? face : at, many = shots.length > 1;
  const text = (drawn || finding || bare) && (
    <span ref={words} className="prompt-words" data-two={(width >= TWO && !finding) || undefined} data-more={(fit.more && !finding) || undefined}>
      <span ref={run} className="prompt-run">
        <PromptWords prompt={prompt} from={from} to={from + MOST} terms={terms} fills={fills} />
      </span>
    </span>
  );
  return (
    <div className="prompt-pic" data-bare={bare || undefined} data-up={(!out && up) || undefined} data-found={finding || undefined} data-out={out || undefined}
      style={{ '--rise': `${rise}px` } as React.CSSProperties} onPointerEnter={peek} onPointerMove={peek} onPointerLeave={leave}>
      <button type="button" className="prompt-back" aria-label={`复制「${prompt.title}」的提示词`} onClick={copy}
        onPointerEnter={() => up && !busy() && to('words', READ_MS)} onBlur={() => to('', 0)}
        onFocus={(event) => {
          if (!event.currentTarget.matches(':focus-visible')) return;
          setDrawn(true);
          to('words', 0);
        }}>
        {!bare && text}
        {(drawn || finding || bare) && (
          <span className="prompt-foot">
            <b><Hits text={prompt.title} terms={terms} /></b>
            <Copied said={said} />
          </span>
        )}
      </button>
      <button type="button" className="prompt-face" data-face="" aria-label={`展开「${prompt.title}」`} onClick={open}
        onPointerEnter={() => up && to('name', BACK_MS)} onPointerMove={many ? look : undefined}>
        {bare ? text : shots.map(({ small }, index) => (index === 0 || drawn || index === shown) && (
          <Picture key={index} src={small} edge={index === shown} lostLabel={unavailableLabel('image')} data-on={index === shown || undefined} />
        ))}
        {many && drawn && (
          <span className="prompt-many" aria-hidden="true">
            {shots.map((_, index) => <i key={index} data-on={index === shown || undefined} />)}
          </span>
        )}
      </button>
    </div>
  );
});
