// 展开着的那块怎么复制：点按钮、点全文、按 ⌘C 都是它。全文上扫过一道，按钮写「已复制」。
import { useEffect, type Ref } from 'react';
import type { Prompt } from '../../bridge';
import { useCopied } from './Copied';
import type { BoxAt } from './SideParts';
import { sweep } from './sweep';
import type { PanelState } from './Wall';

export interface CopyHere {
  prompt: Prompt;
  at: BoxAt;
  state: PanelState;
  /** 按 ⌘C 时用的 */
  copyRef: Ref<() => void>;
  onCopy(prompt: Prompt): void;
}

/** 刚复制过没有；复制 */
export function useCopyHere({ prompt, at, state, copyRef, onCopy }: CopyHere): [boolean, () => void] {
  const [said, say] = useCopied();
  const copy = () => {
    onCopy(prompt);
    sweep([at.run.current]);
    say();
  };
  useEffect(() => {
    if (state.gone || !copyRef || typeof copyRef === 'function') return;
    copyRef.current = copy;
    return () => {
      if (copyRef.current === copy) copyRef.current = null;
    };
  });
  return [said, copy];
}
