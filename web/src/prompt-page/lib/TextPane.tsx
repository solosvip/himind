// 文字那一类的右边：正读着的那条。最上面一句大字说它做什么（没有那句的写题目），下面是出处、按钮、全文。
// 换一条时只有大字和全文淡着换，出处、按钮那两行一动不动。这一栏多高、停在哪由 deskScroll 定。
import { useMemo } from 'react';
import type { Prompt } from '../../bridge';
import type { Fills } from '../../prompts';
import { countText, wordCount } from '../../shared';
import { Lead } from './Lead';
import { startFilling } from './PromptText';
import { PromptActs, PromptBox, PromptMeta, PromptMore, PromptStar, type BoxAt } from './SideParts';
import type { PromptActs as Acts } from './usePromptActs';

export interface TextPaneProps extends Omit<Acts, 'onCopy' | 'onHome'> {
  /** 去它在的那个合集；搜着、筛着时才有 */
  onHome: Acts['onHome'] | null;
  prompt: Prompt;
  fills: Fills;
  terms: readonly string[];
  /** 左右两边一共多宽 */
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
  const { id, text } = prompt;
  const size = useMemo(() => sizeOf(Object.values(wordCount(text)).reduce((sum, one) => sum + one)), [text]);
  return (
    <section className="prompt-read" data-prompt={id} aria-label={prompt.title}>
      <Lead id={id} text={prompt.line ?? prompt.title} terms={terms} width={width} />
      <PromptMeta prompt={prompt} facts={[size]} onItem={acts.onItem} onHome={acts.onHome} />
      <PromptActs {...acts} prompt={prompt} fills={fills} said={said} onFill={() => startFilling(at.text.current)}>
        <span className="prompt-marks">
          <PromptStar prompt={prompt} onStar={acts.onStar} />
          <PromptMore prompt={prompt} onMore={acts.onMore} />
        </span>
      </PromptActs>
      <PromptBox key={`text${id}`} at={at} prompt={prompt} fills={fills} terms={terms} onCopy={acts.onCopy} onFill={acts.onFill}
        onScroll={(event) => onRead(event.currentTarget.scrollTop)} />
    </section>
  );
}
