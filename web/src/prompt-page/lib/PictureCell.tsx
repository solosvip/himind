// 墙上的一张图。平时没有字；指着它停一小会儿，画面往上抬一截，露出背后纸上的名字和复制；指到那一行，再往上抬，提示词露出来。
// 点名字那一行（连同露出来的字）复制，点画面在下面展开。一条里有几张图的，左右划就看别的。正在搜时每张都抬着，露出搜到的那两行。
// 没有配图的：一张纸，字直接露着，大到铺满这张纸（usePaper），点字展开、点名字复制。展开着的那一格空着，点它收起。
// 路过不算指着；页面自己在滚、在展开时从鼠标底下经过的也不算（busy）。背后的字抬起来才画：平时看不见，几十格都画会拖慢滚动。
import { memo, useEffect, useLayoutEffect, useRef, useState, type MouseEvent, type PointerEvent } from 'react';
import { Picture, unavailableLabel } from '../../parts';
import { hitsIn, leadIn } from '../../prompts';
import { Beside } from './Beside';
import { Copied, useCopied } from './Copied';
import type { CellProps } from './KindWall';
import { shotsOf, wallFaces } from './pictureRows';
import { Hits, PromptWords } from './PromptWords';
import { px } from './sizes';
import { sweep } from './sweep';
import { usePaper } from './usePaper';
import './promptWords.css';
import './pictureCell.css';

/** 停多久才抬、才再抬；移开多久落回去 */
const PEEK_MS = 110, READ_MS = 130, BACK_MS = 120, LEAVE_MS = 60;
/** 搜到的露两行多高，画面最少还留多高（留不下的不露那两行）；够宽的分两栏 */
const FOUND = 52, FACE = 60, TWO = 600;
/** 背后的字一行多高（type-prompt-words）；抬到顶，画面底下也留着这么一条 */
const LINE = 20, SLIVER = 28;
/** 写到第几个字为止：照小字满满一格算，再多也看不见 */
const enough = (width: number, height: number) => Math.ceil((width * height) / 60_000) * 500;

type Up = '' | 'name' | 'words';

export const PictureCell = memo(function PictureCell({ prompt, home, width, height, terms, fills, out, face, busy, onOpen, onCopy }: CellProps) {
  const shots = shotsOf(prompt), bare = shots.length === 0, finding = terms.length > 0, foot = px('--prompt-foot');
  const [up, setUp] = useState<Up>(''), [drawn, setDrawn] = useState(false), [at, setAt] = useState(0), [said, say] = useCopied();
  const words = useRef<HTMLSpanElement>(null), run = useRef<HTMLSpanElement>(null), timer = useRef(0), waiting = useRef(false);
  const hit = finding ? hitsIn(prompt.text, terms)[0] : undefined, from = hit ? leadIn(prompt.text, hit[0]) : 0;

  // 抬多高：刚好露出这些字；字多的抬到三分之二，底下淡出。只差一行就露全的，再抬一点
  const most = Math.round(Math.min(height - foot, Math.max(Math.min(148, height - SLIVER), height * 0.66)));
  const [fit, setFit] = useState({ rise: foot, more: false });
  useLayoutEffect(() => {
    const el = words.current;
    if (!el || finding || bare) return;
    el.dataset.measure = '';
    const need = el.offsetHeight + foot + 8;
    delete el.dataset.measure;
    const all = need <= Math.max(most, Math.min(most + LINE, height - SLIVER));
    setFit({ rise: all ? need : most, more: !all });
  }, [drawn, finding, bare, most, width, height, prompt, fills]);
  const rise = finding ? foot + (hit && height >= foot + FOUND + FACE ? FOUND : 0) : fit.rise;
  const paper = usePaper(words, { on: bare, finding, width, room: height - foot, prompt, fills });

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
  const faces = wallFaces(shots), many = faces.length > 1;
  const look = (event: PointerEvent<HTMLElement>) => {
    const { left, width: wide } = event.currentTarget.getBoundingClientRect();
    setAt(faces[Math.min(faces.length - 1, Math.max(0, Math.floor(((event.clientX - left) / wide) * faces.length)))]!);
  };
  const open = (event: MouseEvent) => onOpen(prompt, at, event.detail === 0);
  const copy = () => {
    onCopy(prompt);
    sweep([run.current]);
    say();
  };

  const shown = out ? face : at;
  const text = (drawn || finding || bare) && (
    <span ref={words} className="prompt-words" data-two={(width >= TWO && !finding) || undefined} data-size={paper.size || undefined}
      data-more={(bare ? paper.more : fit.more && !finding) || undefined}>
      <span ref={run} className="prompt-run">
        <PromptWords prompt={prompt} from={from} to={from + enough(width, height)} terms={terms} fills={fills} />
      </span>
    </span>
  );
  return (
    <div className="prompt-pic" data-prompt={prompt.id} data-bare={bare || undefined} data-up={(!out && up) || undefined}
      data-found={finding || undefined} data-out={out || undefined}
      style={{ '--rise': `${rise}px` } as React.CSSProperties} onPointerEnter={peek} onPointerMove={peek} onPointerLeave={leave}>
      <button type="button" className="prompt-back" aria-label={out ? `收起「${prompt.title}」` : `复制「${prompt.title}」的提示词`} onClick={out ? open : copy}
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
            {home && <Beside named>{home}</Beside>}
            <Copied said={said} />
          </span>
        )}
      </button>
      <button type="button" className="prompt-face" data-face="" aria-label={`${out ? '收起' : '展开'}「${prompt.title}」`} onClick={open}
        onPointerEnter={() => up && to('name', BACK_MS)} onPointerMove={many ? look : undefined}>
        {bare ? text : shots.map(({ small }, index) => (index === 0 || drawn || index === shown) && (
          <Picture key={index} src={small} keep edge={index === shown} lostLabel={unavailableLabel('image')} data-on={index === shown || undefined} />
        ))}
        {many && drawn && (
          <span className="prompt-many" aria-hidden="true">
            {faces.map((index) => <i key={index} data-on={index === shown || undefined} />)}
          </span>
        )}
      </button>
    </div>
  );
});
