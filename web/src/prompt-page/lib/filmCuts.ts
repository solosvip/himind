// 一条视频剪成几截：照提示词里写的时间段，从头接到尾。和后台截画面用的是同一个剪法（app/Sources/Agent/Prompts/PromptFrames.swift 的 cuts）：
// 两边对不上时，这一截里摆的会是隔壁那截的画面。
import type { PromptSegment } from '../../bridge';

/** 一截：从第几秒到第几秒 */
export interface Cut {
  from: number;
  to: number;
  /** 写着这几秒的是第几段字；字里没写到的、整条没分段的是 null */
  beat: number | null;
}

/** 开头落在视频外面的不算，剩不到两段就不剪；写着的没从头起、没到头，那一截另剪出来 */
export function cutsOf(seconds: number, segments: readonly PromptSegment[]): Cut[] {
  const inside = segments.map((one, beat) => ({ ...one, beat })).filter((one) => one.start < seconds - 0.2);
  const [first, last] = [inside[0], inside.at(-1)];
  if (!first || !last || inside.length < 2) return [{ from: 0, to: seconds, beat: null }];
  const edges: { at: number; beat: number | null }[] = inside.map(({ start, beat }) => ({ at: start, beat }));
  if (first.start > 0.3) edges.unshift({ at: 0, beat: null });
  else edges[0] = { at: 0, beat: first.beat };
  if (last.end > last.start && seconds - last.end > 1.5) edges.push({ at: last.end, beat: null });
  return edges.map(({ at, beat }, index) => ({ from: at, to: edges[index + 1]?.at ?? seconds, beat })).filter((one) => one.from < one.to);
}
