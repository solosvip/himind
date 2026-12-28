// 文字那一类的右边：正读着的那条。最上面一句大字说它做什么（没有那句的写题目），下面是出处、按钮、全文。
// 换一条时只有大字和全文淡着换，出处、按钮那两行一动不动：大字不管长短都占一样高（最长的那句要折几行就是几行）。这一栏多高、停在哪由 deskScroll 定。
import { Fragment, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { Prompt } from '../../bridge';
import { hitsIn, type Fills } from '../../prompts';
import { countText, wordChunks, wordCount } from '../../shared';
import { leadLines } from './leadLines';
import { startFilling } from './PromptText';
import { Hits } from './PromptWords';
import { PromptActs, PromptBox, PromptMeta, PromptMore, PromptStar, type BoxAt } from './SideParts';
import type { PromptActs as Acts } from './usePromptActs';

export interface TextPaneProps extends Omit<Acts, 'onCopy'> {
  prompt: Prompt;
  fills: Fills;
  terms: readonly string[];
  /** 左右两边一共多宽：变了，大字重新折行 */
  width: number;
  at: BoxAt;
  /** 刚复制过这一条 */
  said: boolean;
  onCopy(): void;
  onFill(raw: string, to: string): void;
  onUnfill(): void;
  /** 全文滚到哪了 */
  onRead(top: number): void;
}

const sizeOf = (count: number) => `${countText(count, ' ')}${count < 10_000 ? ' ' : ''}字`;

export function TextPane({ prompt, fills, terms, width, at, said, onRead, ...acts }: TextPaneProps) {
  const { id, text } = prompt, { lead, most } = useLeadRoom(width);
  const size = useMemo(() => sizeOf(Object.values(wordCount(text)).reduce((sum, one) => sum + one)), [text]);
  return (
    <section className="prompt-read" data-prompt={id} aria-label={prompt.title}>
      <p key={`lead${id}`} ref={lead} className="prompt-lead" style={{ minHeight: `${Math.max(2, Math.ceil(LONGEST / Math.floor(most)))}lh` }}>
        {leadLines(prompt.line ?? prompt.title, most).map((line, n) => (
          <Fragment key={n}>
            {n > 0 && <br />}
            <LeadLine text={line} terms={terms} />
          </Fragment>
        ))}
      </p>
      <PromptMeta prompt={prompt} facts={[size]} onItem={acts.onItem} />
      <PromptActs {...acts} prompt={prompt} fills={fills} said={said} onFill={() => startFilling(at.text.current)}>
        <PromptStar prompt={prompt} onStar={acts.onStar} />
        <PromptMore prompt={prompt} onMore={acts.onMore} />
      </PromptActs>
      <PromptBox key={`text${id}`} at={at} prompt={prompt} fills={fills} terms={terms} onCopy={acts.onCopy} onFill={acts.onFill}
        onScroll={(event) => onRead(event.currentTarget.scrollTop)} />
    </section>
  );
}

/** 搜到了词的标黄；别的按词包起来，再折行也不从一个词中间断开 */
function LeadLine({ text, terms }: { text: string; terms: readonly string[] }) {
  if (hitsIn(text, terms).length) return <Hits text={text} terms={terms} />;
  return wordChunks(text).map((one, n) => <span key={n} className="prompt-chunk">{one}</span>);
}

/** 大字一行最多几个字（再宽就不好读了，textDesk.css 的 max-width 多留半个字）；估宽窄会差一点，量出来的再让一点。最长的一句几个字（说明书里要的） */
const MOST = 21.3, SPARE = 0.3, LONGEST = 36;

function useLeadRoom(width: number) {
  const lead = useRef<HTMLParagraphElement>(null), [most, setMost] = useState(MOST);
  useLayoutEffect(() => {
    const el = lead.current!;
    setMost(Math.min(MOST, el.clientWidth / parseFloat(getComputedStyle(el).fontSize) - SPARE));
  }, [width]);
  return { lead, most };
}
