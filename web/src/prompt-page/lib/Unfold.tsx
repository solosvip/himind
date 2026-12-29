// 点开一张图，在它那一排下面展开的那块：左边大图（UnfoldPictures），右边题目、出处、按钮、全文（UnfoldSide）；窄得摆不下两栏的，图在上、字在下。
// 多大照 unfoldSizes，量好了把高报给墙（state.report），怎么撑开、怎么飞过去是墙的事。
import { useEffect, useLayoutEffect, useRef, type Ref } from 'react';
import type { Prompt } from '../../bridge';
import type { Fills } from '../../prompts';
import { ratioName, shotsOf } from './pictureRows';
import { px } from './sizes';
import { UnfoldPictures } from './UnfoldPictures';
import { UnfoldSide } from './UnfoldSide';
import { mostWords, unfoldSizes } from './unfoldSizes';
import { useNewLead } from './useNewLead';
import type { PromptActs } from './usePromptActs';
import type { PanelState } from './Wall';
import './unfold.css';

/** 对展开着的这一条能做的 */
export interface UnfoldActs extends Omit<PromptActs, 'onHome'> {
  /** 去它在的那个合集；搜着、筛着时才有 */
  onHome: PromptActs['onHome'] | null;
  onFill(prompt: Prompt, raw: string, to: string): void;
  onUnfill(prompt: Prompt): void;
  onClose(): void;
}

export interface UnfoldProps extends UnfoldActs {
  prompt: Prompt;
  fills: Fills | undefined;
  /** 搜的词：全文里标黄 */
  terms: readonly string[];
  /** 正看着第几张；视频是从第几秒起 */
  face: number;
  /** 墙多宽、工具栏下面露着多高 */
  width: number;
  view: number;
  state: PanelState;
  /** 是一套的：前几步能做出几张图来，那几张不用自己另配 */
  made?: number;
  /** 按 ⌘C 时用的：和点「复制提示词」一样 */
  copyRef: Ref<() => void>;
}

export function Unfold(props: UnfoldProps) {
  const { prompt, face, width, view, state, onClose } = props, pad = px('--prompt-pad'), shots = shotsOf(prompt), at = Math.min(face, shots.length - 1);
  const sizes = unfoldSizes(shots, width, view, { pad, thumbs: px('--prompt-thumb') + px('--sp-12') });
  const { stacked, gap, lane, under } = sizes, high = shots.length ? sizes.shots[at]!.height + under : 0, words = useRef(0);
  // 正看着整张拼图时，比例还写它自己那一格的
  const shot = shots[at]?.sheet ? shots[at - 1] : shots[at], opened = useRef(false);
  useEffect(() => void (opened.current = true), []);
  useNewLead(prompt, () => state.onFace(0));
  // 字那一栏先排好（它是里面的，先跑），再报整块多高
  useLayoutEffect(() => state.report((stacked && high ? high + gap : 0) + words.current + 2 * pad));
  return (
    <div className="prompt-in" data-prompt={prompt.id} data-stacked={stacked || undefined} style={{ gap }} role="group" aria-label={prompt.title}>
      {shots.length > 0 && <UnfoldPictures {...{ shots, sizes, onClose }} face={at} opened={opened.current} onFace={state.onFace} />}
      <UnfoldSide {...props} wide={shots.length && !stacked ? width - lane - gap : width} tall={stacked ? 0 : high} most={mostWords(view, pad, stacked, !high)}
        facts={shot ? [ratioName(shot.fullWidth, shot.fullHeight)] : []} onLaid={(tall) => void (words.current = tall)} />
    </div>
  );
}
