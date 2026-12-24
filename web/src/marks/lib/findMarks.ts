import { markParts } from '../../shared';
import { placeOf, type Spot } from './quotePlace';
import { rangeOf, textRuns } from './textRuns';

export interface Marking {
  /** 搜的词；quoted 时是一句原话，一行一行的 */
  words: readonly string[];
  /** 是从知识库点过来的一句原话：只标它自己那一处 */
  quoted: boolean;
}

/** 一段字里搜到的词在哪：[起, 止)（照 markParts：英文不分大小写，长的词先认） */
export function hitSpans(text: string, words: readonly string[]): [number, number][] {
  const spans: [number, number][] = [];
  let at = 0;
  for (const part of markParts(text, words)) {
    if (part.hit) spans.push([at, at + part.text.length]);
    at += part.text.length;
  }
  return spans;
}

/** root 里要标的那几处，照页上的先后；wanted 说哪些字算数（评论、藏着的不算） */
export function findMarks(root: Element, { words, quoted }: Marking, wanted: (node: Node) => boolean): Range[] {
  const runs = textRuns(root, wanted);
  const every = (): Spot[] => runs.flatMap(({ text }, run) => hitSpans(text, words).map(([from, to]) => ({ run, from, to })));
  const spots = quoted ? placeOf(runs.map((run) => run.text), words) : every();
  return spots.map(({ run, from, to }) => rangeOf(runs[run]!, from, to));
}
