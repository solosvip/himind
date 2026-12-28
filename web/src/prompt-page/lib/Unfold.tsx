// 点开一张图，在它那一排下面展开的那块：左边大图，右边题目、出处、按钮、全文；窄得摆不下两栏的，图在上、字在下。
// 多大照 unfoldSizes，字分几栏照 wordColumns，量好了把高报给墙（state.report），怎么撑开、怎么飞过去是墙的事。
// 点字也是复制；正在选字的、点的是能改的那几处的不算。
import { useEffect, useLayoutEffect, useRef, type Ref } from 'react';
import type { Prompt } from '../../bridge';
import { Button, RowButton, useNow } from '../../parts';
import { slotNames, type Fills } from '../../prompts';
import { dateText } from '../../shared';
import { useKeyText } from '../../shortcuts';
import { Copied, useCopied } from './Copied';
import { ratioName, shotsOf } from './pictureRows';
import { PromptText, startFilling } from './PromptText';
import { References } from './References';
import { px } from './sizes';
import { sweep } from './sweep';
import { isCode } from './textPieces';
import { UnfoldPictures } from './UnfoldPictures';
import { unfoldSizes } from './unfoldSizes';
import type { PanelState } from './Wall';
import { fadeEdges, layWords } from './wordColumns';
import './promptWords.css';
import './unfold.css';

/** 对展开着的这一条能做的 */
export interface UnfoldActs {
  onCopy(prompt: Prompt): void;
  onStar(prompt: Prompt): void;
  onFill(prompt: Prompt, raw: string, to: string): void;
  onUnfill(prompt: Prompt): void;
  /** 打开原来那条收藏 */
  onItem(prompt: Prompt): void;
  onClose(): void;
}

export interface UnfoldProps extends UnfoldActs {
  prompt: Prompt;
  fills: Fills | undefined;
  /** 正看着第几张 */
  face: number;
  /** 墙多宽、工具栏下面露着多高 */
  width: number;
  view: number;
  state: PanelState;
  /** 按 ⌘C 时用的：和点「复制提示词」一样 */
  copyRef: Ref<() => void>;
}

const NONE: Fills = {};
const HEARD = { picture: '识别自图片', video: '识别自视频' };

export function Unfold({ prompt, fills = NONE, face, width, view, state, copyRef, ...acts }: UnfoldProps) {
  const side = useRef<HTMLDivElement>(null), box = useRef<HTMLDivElement>(null), text = useRef<HTMLDivElement>(null), run = useRef<HTMLSpanElement>(null);
  const [said, say] = useCopied(), key = useKeyText(), now = useNow(60_000), picked = useRef('');
  const pad = px('--prompt-pad'), shots = shotsOf(prompt), at = Math.min(face, shots.length - 1);
  const sizes = unfoldSizes(shots, width, view, { pad, thumbs: px('--prompt-thumb') + px('--sp-12') });
  const { stacked, gap, lane, under } = sizes, high = shots.length ? sizes.shots[at]!.height + under : 0, code = isCode(prompt.text);
  const words = shots.length && !stacked ? width - lane - gap : width;

  // 排好字，量好整块多高，报给墙
  useLayoutEffect(() => {
    const [aside, frame, body] = [side.current!, box.current!, text.current!], most = Math.min(view - 2 * pad - 72, 640);
    const tall = layWords({ side: aside, box: frame, text: body, code }, stacked ? 0 : high, stacked ? 480 : most);
    state.report((stacked && high ? high + gap : 0) + tall + 2 * pad);
  }, [prompt, high, words, view, code, stacked]);

  const copy = () => {
    acts.onCopy(prompt);
    sweep([run.current]);
    say();
  };
  useEffect(() => {
    if (state.gone || !copyRef || typeof copyRef === 'function') return;
    copyRef.current = copy;
    return () => {
      if (copyRef.current === copy) copyRef.current = null;
    };
  });
  const places = slotNames(prompt).length, changed = Object.keys(fills).length > 0, { width: w, height: h } = whole(shots[at]);
  return (
    <div className="prompt-in" data-stacked={stacked || undefined} style={{ gap }} role="group" aria-label={prompt.title}>
      {shots.length > 0 && <UnfoldPictures {...{ shots, sizes }} face={at} onFace={state.onFace} onClose={acts.onClose} />}
      <div ref={side} className="prompt-side" data-part="side" style={{ width: words }}>
        <header className="prompt-top">
          <h2>{prompt.title}</h2>
          <RowButton icon={prompt.starred ? 'starFill' : 'star'} label={prompt.starred ? '取消标星' : '标星'} shortcut={key('star')} tone="star"
            pressed={prompt.starred} onClick={() => acts.onStar(prompt)} />
          <RowButton icon="close" label="收起" shortcut="Esc" onClick={acts.onClose} />
        </header>
        <p className="prompt-meta">
          {prompt.model && <span>{prompt.model}</span>}
          {w > 0 && <span>{ratioName(w, h)}</span>}
          <span>
            <button type="button" className="prompt-from part-focus" data-tip="打开原收藏" onClick={() => acts.onItem(prompt)}>
              {prompt.author || '原收藏'}
            </button>
          </span>
          <span>{dateText(prompt.published ?? prompt.saved, now)}</span>
          {prompt.heard && <span>{HEARD[prompt.heard]}</span>}
        </p>
        <div className="prompt-acts">
          <Button variant="primary" className="prompt-copy" data-main="" onClick={copy}>
            <Copied said={said} quiet />
            <span>{said ? '已复制' : '复制提示词'}</span>
          </Button>
          {places > 0 && <Button onClick={() => startFilling(text.current)}>{`填写 ${places} 处`}</Button>}
          {changed && <Button onClick={() => acts.onUnfill(prompt)}>恢复原文</Button>}
          <References prompt={prompt} />
        </div>
        <div ref={box} className="prompt-box" onScroll={(event) => fadeEdges(event.currentTarget)}>
          <div ref={text} className="prompt-text" data-code={code || undefined}
            onPointerDown={() => void (picked.current = String(getSelection()))}
            onClick={(event) => {
              const slot = event.target instanceof Element && event.target.closest('.prompt-slot');
              if (!slot && !picked.current && !String(getSelection())) copy();
            }}>
            <span ref={run} className="prompt-run">
              <PromptText prompt={prompt} fills={fills} onFill={(raw, to) => acts.onFill(prompt, raw, to)} />
            </span>
          </div>
        </div>
      </div>
    </div>
  );
}

const whole = (shot: ReturnType<typeof shotsOf>[number] | undefined) => ({ width: shot?.fullWidth ?? 0, height: shot?.fullHeight ?? 0 });
