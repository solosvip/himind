// 一条提示词的字（只看，不能改）：换过的地方写换上的字，搜到的词标黄，作者用来加粗加重的星号放淡。标黄的题目也在这里。
import { memo } from 'react';
import type { Prompt } from '../../bridge';
import { hitsIn, type Fills } from '../../prompts';
import { piecesOf } from './textPieces';

export interface PromptWordsProps {
  prompt: Prompt;
  /** 从原文第几个字写到第几个字 */
  from?: number;
  to?: number;
  terms?: readonly string[];
  fills?: Fills;
}

export const PromptWords = memo(function PromptWords({ prompt, from, to, terms, fills }: PromptWordsProps) {
  return piecesOf(prompt, { from, to, terms }).map(({ kind, at, text, hit }) => {
    if (kind === 'plain') return text;
    if (kind === 'mark') return <mark key={at}>{text}</mark>;
    if (kind === 'dim') return <span key={at} className="prompt-dim">{text}</span>;
    const words = fills?.[text] ?? text;
    return <span key={at} className="prompt-slot">{hit ? <mark>{words}</mark> : words}</span>;
  });
});

/** 一小段字（题目）里搜到的标黄 */
export function Hits({ text, terms }: { text: string; terms: readonly string[] }) {
  const hits = hitsIn(text, terms);
  return (
    <>
      {hits.map(([from, to], index) => (
        <span key={from}>
          {text.slice(hits[index - 1]?.[1] ?? 0, from)}
          <mark>{text.slice(from, to)}</mark>
        </span>
      ))}
      {text.slice(hits.at(-1)?.[1] ?? 0)}
    </>
  );
}
