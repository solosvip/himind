// 画面底下那条细线：从头到尾照分段断开，长短就是秒数；放到哪，黑的那一截就到哪。
// 没分段的是一整条；段多得断不开的（一段只剩几个像素），缝跟着小。放到哪每一帧直接改样式，不走 React。
import { useMemo, type Ref } from 'react';
import { oneLine, spotAt, type FilmLine } from './filmRows';
import type { Cut } from './filmCuts';

/** 两截之间 */
const GAP = 2;

export const useRule = (cuts: readonly Cut[], width: number): FilmLine => useMemo(() => oneLine(cuts, width, GAP), [cuts, width]);

/** 放到第几秒时，黑的那一截的样式 */
export const playedTo = (line: FilmLine, seconds: number): string => `inset(0 ${Math.max(0, line.w - spotAt(line, seconds))}px 0 0)`;

export function FilmRule({ line, played }: { line: FilmLine; played: Ref<HTMLSpanElement> }) {
  const cuts = line.parts.map(({ x, w }) => <i key={x} style={{ left: x, width: w }} />);
  return (
    <span className="prompt-rule" aria-hidden="true">
      {cuts}
      <span ref={played} className="prompt-rule-played">{cuts}</span>
    </span>
  );
}
