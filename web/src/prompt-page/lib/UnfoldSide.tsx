// 展开的那块右边那一栏：题目、出处、按钮、全文（图片、视频共用）。字分几栏照 wordColumns，排好了把多高报出去（onLaid）。
// 点字也是复制；正在选字的、点的是能改的那几处和时间的不算。视频放着时（beats），全文自己滚到正放的那一段；刚自己滚过的不抢。
import { useEffect, useLayoutEffect, useRef } from 'react';
import { Button, RowButton, useNow } from '../../parts';
import { slotNames, type Fills } from '../../prompts';
import { dateText } from '../../shared';
import { useKeyText } from '../../shortcuts';
import { Copied, useCopied } from './Copied';
import { PromptText, startFilling, type Beats } from './PromptText';
import { References } from './References';
import { slide } from './slide';
import { sweep } from './sweep';
import { isCode } from './textPieces';
import type { UnfoldProps } from './Unfold';
import { fadeEdges, layWords } from './wordColumns';
import './promptWords.css';

export interface UnfoldSideProps extends UnfoldProps {
  /** 这一栏多宽 */
  wide: number;
  /** 画面那边多高，字跟它齐；0 是字有多少就多高 */
  tall: number;
  /** 画面矮的时候，字最多撑到多高 */
  most: number;
  /** 出处那一行里，模型后面的几样 */
  facts: readonly string[];
  /** 排好了，多高 */
  onLaid(high: number): void;
  /** 字跟着视频走；没有能放的不写 */
  beats?: Beats | null;
  /** 放起来了：没放到的几段退成灰的 */
  live?: boolean;
}

const NONE: Fills = {};
const HEARD = { picture: '识别自图片', video: '识别自视频' };
/** 自己滚过以后，这么久不抢 */
const HANDS_MS = 3000;

export function UnfoldSide({ prompt, fills = NONE, wide, tall, most, facts, onLaid, state, copyRef, beats, live = false, ...acts }: UnfoldSideProps) {
  const side = useRef<HTMLDivElement>(null), box = useRef<HTMLDivElement>(null), text = useRef<HTMLDivElement>(null), run = useRef<HTMLSpanElement>(null);
  const [said, say] = useCopied(), key = useKeyText(), now = useNow(60_000), picked = useRef(''), hands = useRef(-HANDS_MS);
  const code = isCode(prompt.text);

  useLayoutEffect(() => {
    onLaid(layWords({ side: side.current!, box: box.current!, text: text.current!, code }, tall, most));
  }, [prompt, wide, tall, most, code]);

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

  const on = live ? (beats?.on ?? null) : null;
  useEffect(() => {
    const frame = box.current!, part = on === null ? null : frame.querySelector(`[data-beat="${on}"]`);
    if (!part || 'fits' in frame.dataset || performance.now() - hands.current < HANDS_MS || frame.querySelector('.prompt-slot:focus')) return;
    const its = part.getBoundingClientRect(), all = frame.getBoundingClientRect();
    return slide(frame, frame.scrollTop + its.top - all.top - Math.max(24, (all.height - its.height) / 2));
  }, [on]);

  const places = slotNames(prompt).length, changed = Object.keys(fills).length > 0;
  return (
    <div ref={side} className="prompt-side" data-part="side" style={{ width: wide }}>
      <header className="prompt-top">
        <h2>{prompt.title}</h2>
        <RowButton icon={prompt.starred ? 'starFill' : 'star'} label={prompt.starred ? '取消标星' : '标星'} shortcut={key('star')} tone="star"
          pressed={prompt.starred} onClick={() => acts.onStar(prompt)} />
        <RowButton icon="close" label="收起" shortcut="Esc" onClick={acts.onClose} />
      </header>
      <p className="prompt-meta">
        {prompt.model && <span>{prompt.model}</span>}
        {facts.map((one) => <span key={one}>{one}</span>)}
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
      <div ref={box} className="prompt-box" onScroll={(event) => fadeEdges(event.currentTarget)} onWheel={() => void (hands.current = performance.now())}>
        <div ref={text} className="prompt-text" data-code={code || undefined} data-live={live || undefined}
          onPointerDown={() => void (picked.current = String(getSelection()))}
          onClick={(event) => {
            const own = event.target instanceof Element && event.target.closest('.prompt-slot, .prompt-clock');
            if (!own && !picked.current && !String(getSelection())) copy();
          }}>
          <span ref={run} className="prompt-run">
            <PromptText prompt={prompt} fills={fills} onFill={(raw, to) => acts.onFill(prompt, raw, to)}
              beats={beats && { ...beats, onGo: (beat) => (hands.current = -HANDS_MS, beats.onGo(beat)) }} />
          </span>
        </div>
      </div>
    </div>
  );
}
