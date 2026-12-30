// 文字那一类的一格：题目，下面直接是原文，最多六行，没露完的往下淡掉、右上写一共多少字。指着它，右上出「复制」；点它在那一排下面展开全文。
// 展开着的那一格留在原处。搜着的时候露搜到的那一句（peek.ts）。
import { memo, useLayoutEffect, useMemo, useRef, useState, type MouseEvent } from 'react';
import type { ComingItem } from '../../prompts';
import { saidOf } from './Coming';
import { Copied, useCopied } from './Copied';
import type { CellProps } from './KindWall';
import { ENOUGH, peekOf } from './peek';
import { Hits, PromptWords } from './PromptWords';
import { sweep } from './sweep';
import { textSize } from './textSize';
import './promptWords.css';
import './textCell.css';

export const TextCell = memo(function TextCell({ prompt, width, height, terms, fills, out, onOpen, onCopy }: CellProps) {
  const peek = useRef<HTMLDivElement>(null), run = useRef<HTMLSpanElement>(null), [said, say] = useCopied(), [cut, setCut] = useState(false);
  const { text, title } = prompt, { said: line, from } = useMemo(() => peekOf(prompt, terms, width), [prompt, terms, width]);
  useLayoutEffect(() => {
    const el = peek.current!;
    setCut(from > 0 || el.scrollHeight > el.clientHeight + 1);
  }, [text, fills, line, from, width, height]);
  const open = (event: MouseEvent) => {
    // 刚在原文上选了几个字的不算点
    if (!String(getSelection())) onOpen(prompt, 0, event.detail === 0);
  };
  const copy = (event: MouseEvent) => {
    event.stopPropagation();
    onCopy(prompt);
    sweep([run.current]);
    say();
  };
  return (
    <article className="prompt-note" data-prompt={prompt.id} data-cut={cut || undefined} data-said={said || undefined} onClick={open}>
      <header>
        <h3>
          <button type="button" className="part-focus" data-face="" aria-expanded={out} onMouseDown={(event) => event.preventDefault()}>
            <Hits text={title} terms={terms} />
          </button>
        </h3>
        {cut && <span className="prompt-note-size">{textSize(text)}</span>}
        <button type="button" className="prompt-note-copy part-focus" aria-label={`复制「${title}」的提示词`}
          onMouseDown={(event) => event.preventDefault()} onClick={copy}>
          <Copied said={said} quiet />
          {said ? '已复制' : '复制'}
        </button>
      </header>
      <div ref={peek} className="prompt-peek">
        {line && <span className="prompt-peek-said"><Hits text={line} terms={terms} />{'\n'}</span>}
        <span ref={run} className="prompt-run">
          <PromptWords prompt={prompt} from={from} to={from + ENOUGH} terms={terms} fills={fills} breaks="one" />
        </span>
      </div>
    </article>
  );
});

/** 正在来的一条：写着走到哪了 */
export function ComingNote({ one }: { one: ComingItem }) {
  return (
    <article className="prompt-note" data-coming="">
      <header>
        <h3 title={one.problem ?? undefined}>{saidOf(one)}</h3>
      </header>
    </article>
  );
}
