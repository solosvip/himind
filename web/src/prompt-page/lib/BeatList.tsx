// 没有视频的一条，点开以后封面底下列着每几秒在演什么。点一段，右边的原文滚到那一段。
import type { PromptSegment } from '../../bridge';
import { clockText } from '../../shared';
import './beatList.css';

/** 一行多高；画面比这宽分两栏 */
export const BEAT_HIGH = 28;
const TWO = 560;

export const beatRows = (count: number, width: number): number => Math.ceil(count / (width >= TWO ? 2 : 1));

export interface BeatListProps {
  segments: readonly PromptSegment[];
  width: number;
  /** 留了多高；放不下的在里面滚 */
  high: number;
  on: number | null;
  onPick(beat: number): void;
}

export function BeatList({ segments, width, high, on, onPick }: BeatListProps) {
  const rows = beatRows(segments.length, width), over = rows * BEAT_HIGH > high, columns = width >= TWO ? '1fr 1fr' : '100%';
  const down = { gridAutoFlow: 'column', gridTemplateRows: `repeat(${rows}, ${BEAT_HIGH}px)` };
  return (
    // 放得下的从上往下、再到右边一栏；要滚的一行行往下，不用滚到底再回来看右边
    <ol className={over ? 'prompt-beats part-fade-y' : 'prompt-beats'}
      style={{ height: high, gridTemplateColumns: columns, gridAutoRows: BEAT_HIGH, ...(over ? {} : down) }}>
      {segments.map(({ start, line }, n) => (
        <li key={n}>
          <button type="button" className="part-focus" aria-current={n === on || undefined} onClick={() => onPick(n)}>
            <time>{clockText(start)}</time>
            <span>{line}</span>
          </button>
        </li>
      ))}
    </ol>
  );
}
