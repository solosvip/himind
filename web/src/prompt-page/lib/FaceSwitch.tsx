// 外文的一条，按钮那一排里换着看「原文」「中文」的那颗（提示词第 08 张）：看着的那一格垫着白的，换着看时滑过去。
// 还没有中文的，点了当场翻，它自己就是进度：白的先退出去，再从左边长到几成，翻好了落在「中文」上。从头到尾一样宽，旁边的按钮不动。
import { useSyncExternalStore, type CSSProperties } from 'react';
import type { Prompt } from '../../bridge';
import { Segmented, StatusDot } from '../../parts';
import { faceOf, type Face, type Translating } from '../../prompts';
import './faceSwitch.css';

const FACES = [{ value: 'original', label: '原文' }, { value: 'chinese', label: '中文' }] as const;

export interface FaceSwitchProps {
  prompt: Prompt;
  translating: Translating;
  onFace(prompt: Prompt, face: Face): void;
}

export function FaceSwitch({ prompt, translating, onFace }: FaceSwitchProps) {
  const face = faceOf(prompt), percent = useSyncExternalStore(translating.subscribe, () => translating.get().get(prompt.id) ?? null), busy = percent !== null;
  return (
    <div className="prompt-swap" data-shows={face} data-busy={busy || undefined} style={{ '--done': (percent ?? 0) / 100 } as CSSProperties}>
      <span className="prompt-swap-track" aria-hidden="true"><i /></span>
      {/* 翻着时照旧在，只是看不见：用键盘点的，焦点还留在这一颗上 */}
      <Segmented surface="block" label="看原文还是中文" options={FACES} value={face} onChange={(to) => onFace(prompt, to)} />
      {busy && (
        <span className="prompt-swap-busy" role="progressbar" aria-label="翻译进度" aria-valuemin={0} aria-valuemax={100} aria-valuenow={percent}>
          正在翻译
          {percent > 0 ? <b>{percent}%</b> : <StatusDot state="running" />}
        </span>
      )}
    </div>
  );
}
