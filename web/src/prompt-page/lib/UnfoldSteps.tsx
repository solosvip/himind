// 点开的是一套（先做几张图，再拿它们做成片子的）：最上面一排照先后列着每一步，一打开停在做成的那条；点哪一步，下面换成哪一步的画面和字。
// 每一步右边都有复制，不用一步步点开。标星、移到废纸篓这些快捷键，对着的是眼前这一步（promptView 的 step）。
import type { ReactNode } from 'react';
import type { Prompt } from '../../bridge';
import type { Fills } from '../../prompts';
import { Copied, useCopied } from './Copied';
import { px } from './sizes';
import type { UnfoldProps } from './Unfold';
import './unfoldSteps.css';

export interface UnfoldStepsProps extends UnfoldProps {
  steps: readonly Prompt[];
  /** 正看着哪一步；null 是成品 */
  at: number | null;
  onStep(id: number | null): void;
  fillsOf(prompt: Prompt): Fills | undefined;
  /** 一条怎么画：图片、视频各是各的 */
  render(panel: UnfoldProps): ReactNode;
}

export function UnfoldSteps({ steps, at, onStep, fillsOf, render, ...panel }: UnfoldStepsProps) {
  const { prompt: last, state, face } = panel, all = [...steps, last];
  const now = all.find((one) => one.id === at) ?? last, more = px('--prompt-step') + px('--sp-20');
  return (
    <>
      <ol className="prompt-steps">
        {all.map((one, n) => (
          <Step key={one.id} prompt={one} name={one === last ? '成品' : `第 ${n + 1} 步`} now={one === now} onCopy={panel.onCopy}
            onPick={() => {
              onStep(one === last ? null : one.id);
              state.onFace(0);
            }} />
        ))}
      </ol>
      <div key={now.id} className="prompt-steps-now">
        {render({
          ...panel, prompt: now, made: now === last ? steps.length : 0, face: now === last ? face : 0, fills: fillsOf(now), view: panel.view - more,
          state: { ...state, report: (high) => state.report(high + more) },
        })}
      </div>
    </>
  );
}

function Step({ prompt, name, now, onPick, onCopy }: { prompt: Prompt; name: string; now: boolean; onPick(): void; onCopy(prompt: Prompt): void }) {
  const [said, say] = useCopied(), one = prompt.media.find(({ role, small, src }) => role !== 'video' && role !== 'reference' && (small ?? src));
  return (
    <li className="prompt-step" data-on={now || undefined}>
      <button type="button" className="prompt-step-go part-focus" aria-current={now ? 'step' : undefined} onClick={onPick}>
        {one ? <img src={(one.small?.src ?? one.src)!} alt="" draggable={false} /> : <i />}
        <span>
          <span>{name}</span>
          <b>{prompt.title}</b>
        </span>
      </button>
      <button type="button" className="prompt-step-copy part-focus" aria-label={`复制「${prompt.title}」的提示词`}
        onClick={() => {
          onCopy(prompt);
          say();
        }}>
        <Copied said={said} />
      </button>
    </li>
  );
}
