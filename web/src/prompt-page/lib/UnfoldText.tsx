// 文字那一类展开的那块：左边题目、它做什么、出处、按钮，右边全文；全文不在框里滚，有多长就撑多高，往下读时左边那一栏停在工具栏下面。
// 窄得摆不下两栏的，题目和按钮在上、全文在下。多高量好了报给墙（state.report）。
import { useEffect, useLayoutEffect, useRef } from 'react';
import { RowButton, scrollParent, tokenMs, Words } from '../../parts';
import type { Fills } from '../../prompts';
import { startFilling } from './PromptText';
import { PromptActs, PromptBox, PromptMeta, PromptMore, PromptStar, useBoxAt } from './SideParts';
import { slide } from './slide';
import { textSize } from './textSize';
import type { UnfoldProps } from './Unfold';
import { useCopyHere } from './useCopyHere';
import './unfold.css';
import './unfoldText.css';

const NONE: Fills = {};

export function UnfoldText({ prompt, fills = NONE, terms, state, copyRef, onClose, ...acts }: UnfoldProps) {
  const root = useRef<HTMLDivElement>(null), at = useBoxAt(), [said, copy] = useCopyHere({ prompt, at, state, copyRef, onCopy: acts.onCopy });
  useLayoutEffect(() => state.report(root.current!.offsetHeight));
  useEffect(() => {
    // 搜着点开的：展开好了，头一处搜到的还在眼前以外，就滚过去
    if (!terms.length || state.still) return;
    let stop: (() => void) | undefined;
    const timer = window.setTimeout(() => void (stop = toHit(root.current!)), tokenMs('--t-layout'));
    return () => {
      window.clearTimeout(timer);
      stop?.();
    };
  }, []);
  return (
    <div ref={root} className="prompt-in prompt-reading" data-prompt={prompt.id} data-surface="group" role="group" aria-label={prompt.title}>
      <div className="prompt-side" data-part="side">
        <h2><Words text={prompt.title} /></h2>
        {prompt.line && <p className="prompt-reading-line"><Words text={prompt.line} /></p>}
        <PromptMeta prompt={prompt} facts={[textSize(prompt.text)]} onItem={acts.onItem} onHome={acts.onHome} />
        <PromptActs prompt={prompt} fills={fills} said={said} onCopy={copy} onFill={() => startFilling(at.text.current)}
          onUnfill={() => acts.onUnfill(prompt)} onPutBack={acts.onPutBack} onRemove={acts.onRemove} onFace={acts.onFace} translating={acts.translating}>
          <span className="prompt-marks">
            <PromptStar prompt={prompt} onStar={acts.onStar} />
            <PromptMore prompt={prompt} onMore={acts.onMore} />
          </span>
        </PromptActs>
      </div>
      <div className="prompt-reading-words" data-part="words">
        <PromptBox at={at} prompt={prompt} fills={fills} terms={terms} onCopy={copy} onFill={(raw, to) => acts.onFill(prompt, raw, to)} />
      </div>
      <RowButton className="prompt-reading-close" icon="close" label="收起" shortcut="Esc" onClick={onClose} />
    </div>
  );
}

/** 头一处搜到的滚到这一屏的正中；本来就露着的不动 */
function toHit(panel: HTMLElement): (() => void) | undefined {
  const hit = panel.querySelector('.prompt-text :is(mark, .prompt-slot[data-hit])'), area = scrollParent(panel);
  if (!hit || !area) return;
  const its = hit.getBoundingClientRect(), all = area.getBoundingClientRect(), top = all.top + parseFloat(getComputedStyle(area).paddingTop);
  if (its.top < top || its.bottom > all.bottom) return slide(area, area.scrollTop + (its.top + its.bottom) / 2 - (top + all.bottom) / 2);
}
