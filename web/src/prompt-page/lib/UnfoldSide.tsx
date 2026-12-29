// 展开的那块右边那一栏：题目、出处、按钮、全文（图片、视频共用，几样零件在 SideParts）。字分几栏照 wordColumns，排好了把多高报出去（onLaid）。
// 视频放着时（beats），全文自己滚到正放的那一段；刚自己滚过的不抢。
import { useEffect, useLayoutEffect, useRef } from 'react';
import { RowButton, Words } from '../../parts';
import type { Fills } from '../../prompts';
import { useCopied } from './Copied';
import { startFilling, type Beats } from './PromptText';
import { PromptActs, PromptBox, PromptMeta, PromptMore, PromptStar, toFirstHit, useBoxAt } from './SideParts';
import { slide } from './slide';
import { sweep } from './sweep';
import { isCode } from './textPieces';
import type { UnfoldProps } from './Unfold';
import { layWords } from './wordColumns';

export interface UnfoldSideProps extends UnfoldProps {
  /** 这一栏多宽 */
  wide: number;
  /** 画面那边多高，字跟它齐；0 是字有多少就多高 */
  tall: number;
  /** 画面矮的时候、没有画面的时候，字最多撑到多高 */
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
/** 自己滚过以后，这么久不抢 */
const HANDS_MS = 3000;

export function UnfoldSide({ prompt, fills = NONE, terms, wide, tall, most, facts, onLaid, state, copyRef, beats, live, made, ...acts }: UnfoldSideProps) {
  const side = useRef<HTMLDivElement>(null), at = useBoxAt(), [said, say] = useCopied(), hands = useRef(-HANDS_MS);
  const code = isCode(prompt.text);

  useLayoutEffect(() => {
    onLaid(layWords({ side: side.current!, box: at.box.current!, text: at.text.current!, code }, tall, most));
  }, [prompt, wide, tall, most, code]);
  useLayoutEffect(() => toFirstHit(at.box.current!), []);

  const copy = () => {
    acts.onCopy(prompt);
    sweep([at.run.current]);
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
    const frame = at.box.current!, part = on === null ? null : frame.querySelector(`[data-beat="${on}"]`);
    if (!part || 'fits' in frame.dataset || performance.now() - hands.current < HANDS_MS || frame.querySelector('.prompt-slot:focus')) return;
    const its = part.getBoundingClientRect(), all = frame.getBoundingClientRect();
    return slide(frame, frame.scrollTop + its.top - all.top - Math.max(24, (all.height - its.height) / 2));
  }, [on]);

  return (
    <div ref={side} className="prompt-side" data-part="side" style={{ width: wide }}>
      <header className="prompt-top">
        <h2><Words text={prompt.title} /></h2>
        <PromptStar prompt={prompt} onStar={acts.onStar} />
        <PromptMore prompt={prompt} onMore={acts.onMore} />
        <RowButton icon="close" label="收起" shortcut="Esc" onClick={acts.onClose} />
      </header>
      {prompt.kind === 'web' && prompt.line && <p className="prompt-for">{prompt.line}</p>}
      <PromptMeta prompt={prompt} facts={facts} onItem={acts.onItem} onHome={acts.onHome} />
      <PromptActs prompt={prompt} fills={fills} said={said} made={made} onCopy={copy} onFill={() => startFilling(at.text.current)}
        onUnfill={() => acts.onUnfill(prompt)} onPutBack={acts.onPutBack} onRemove={acts.onRemove} onFace={acts.onFace} translating={acts.translating} />
      <PromptBox at={at} prompt={prompt} fills={fills} terms={terms} live={live} onCopy={copy} onFill={(raw, to) => acts.onFill(prompt, raw, to)}
        onWheel={() => void (hands.current = performance.now())}
        beats={beats && { ...beats, onGo: (beat) => (hands.current = -HANDS_MS, beats.onGo(beat)) }} />
    </div>
  );
}
