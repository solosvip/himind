// 设置「快捷键」里能改的一行（待定第 40 张）：右边是键，点它变成「请按下新的快捷键」，按下就换上，Esc、点别处取消。
// 撞了别的操作：键的左边说撞了谁，按钮「取消」「替换」；不能用的键在同一处说为什么，接着等按。改过的左边有「恢复默认」。
// 不管哪一步都只有一行、行高不变：点一下、按一下，下面的行不能跟着动（2026-11-30 用户定）。
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { celebrate, Button, RowButton, showToast } from '../../parts';
import { actionById, assignKey, comboOf, defaultOf, heldKeys, isChanged, keysOf, pressing, refusal, restoreKeys, takenBy, textOf, type Action, type ActionId, type Combo, type Keymap } from '../../shortcuts';
import { Glyph, How, Keys } from './Keys';

type Step = { at: 'idle' } | { at: 'recording'; held: string[]; no: string | null } | { at: 'taken'; combo: Combo; other: Action };
const IDLE: Step = { at: 'idle' };

interface ShortcutRowProps {
  id: ActionId;
  keymap: Keymap;
  /** 知识库露出来了（「存到知识库」在不在这张表里） */
  later: boolean;
  /** 还没读到后台记着的：看得到，点不了 */
  disabled: boolean;
  /** 同样管用、改不了的键（↑ 或 K 里的 ↑） */
  also?: readonly string[];
}

export function ShortcutRow({ id, keymap, later, disabled, also }: ShortcutRowProps) {
  const action = actionById(id);
  const combo = keymap[id];
  const [step, setStep] = useState<Step>(IDLE);
  const row = useRef<HTMLDivElement>(null);
  const button = useRef<HTMLButtonElement>(null);
  // 用键盘点开的，改完焦点还给这一颗；用鼠标点的不给，免得多一圈焦点框
  const byKeyboard = useRef(false);
  const done = useRef<'changed' | 'cancelled' | 'away' | null>(null);

  // away：点了别处，焦点不抢回来
  const finish = (how: 'changed' | 'cancelled' | 'away') => {
    done.current = how;
    setStep(IDLE);
  };
  // 离开原样之前记下这一行有多高、一直撑着：很窄的窗口里标签和键分两行，点开以后只剩一行，不撑着下面的行会往上跳
  const leave = (next: Step) => {
    const now = row.current;
    if (now && step.at === 'idle') now.style.minHeight = `${now.offsetHeight}px`;
    setStep(next);
  };
  // 换成这一组：别的操作正用着的先问；恢复默认也一样，不声不响地拿走别人的键不行
  const ask = (next: Combo) => {
    const other = takenBy(keymap, id, next, later);
    if (other) leave({ at: 'taken', combo: next, other });
    else take(next);
  };
  const take = (next: Combo) => {
    assignKey(id, next);
    finish('changed');
  };
  const replace = (next: Combo, other: Action) => {
    const old = keymap;
    take(next);
    showToast(`已移除「${other.name}」的快捷键`, { actions: [{ label: '撤销', onClick: () => restoreKeys(old) }] });
  };

  // 改完、取消了：焦点回到那一颗键上；换上了的轻弹一下
  useLayoutEffect(() => {
    if (step.at !== 'idle') return;
    row.current?.style.removeProperty('min-height');
    if (!done.current) return;
    if (done.current !== 'away' && byKeyboard.current) button.current?.focus({ preventScroll: true });
    if (done.current === 'changed') celebrate(button.current?.querySelector('.keys'));
    done.current = null;
  }, [step.at]);

  const latest = useRef({ keymap, action, finish, ask });
  latest.current = { keymap, action, finish, ask };
  useEffect(() => {
    if (step.at !== 'recording') return;
    const stop = (event: Event) => {
      event.preventDefault();
      event.stopImmediatePropagation();
    };
    const down = (event: KeyboardEvent) => {
      stop(event);
      const { keymap, action, finish, ask } = latest.current;
      if (event.repeat) return;
      if (pressing(event)) return setStep({ at: 'recording', held: heldKeys(event), no: null });
      if (event.code === 'Escape' && heldKeys(event).length === 0) return finish('cancelled');
      const next = comboOf(event);
      if (!next) return;
      if (next === keymap[id]) return finish('cancelled');
      const no = refusal(action, next);
      if (no) return setStep({ at: 'recording', held: [], no });
      ask(next);
    };
    const up = (event: KeyboardEvent) => {
      stop(event);
      setStep((was) => (was.at === 'recording' ? { ...was, held: heldKeys(event) } : was));
    };
    window.addEventListener('keydown', down, true);
    window.addEventListener('keyup', up, true);
    return () => {
      window.removeEventListener('keydown', down, true);
      window.removeEventListener('keyup', up, true);
    };
  }, [step.at, id]);

  // 点了别处、窗口到后面去了：取消（等 click，不等按下：按下时行就缩回去，要点的那颗键会从鼠标底下挪走）
  useEffect(() => {
    if (step.at === 'idle') return;
    const away = (event: MouseEvent) => {
      if (!(event.target instanceof Node && row.current?.contains(event.target))) latest.current.finish('away');
    };
    const blur = () => latest.current.finish('away');
    window.addEventListener('click', away, true);
    window.addEventListener('blur', blur);
    return () => {
      window.removeEventListener('click', away, true);
      window.removeEventListener('blur', blur);
    };
  }, [step.at]);

  useEffect(() => {
    if (step.at !== 'taken') return;
    const key = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return;
      event.preventDefault();
      event.stopImmediatePropagation();
      finish('cancelled');
    };
    window.addEventListener('keydown', key, true);
    return () => window.removeEventListener('keydown', key, true);
  }, [step.at]);

  return (
    <div ref={row} className="set-row key-row" data-row={action.name} data-step={step.at}>
      <div className="set-text">
        <div className="set-label">{action.name}</div>
      </div>
      <div className="set-end">
        {step.at === 'idle' && (
          <>
            {isChanged(keymap, id) && <RowButton icon="undo" size="sm" label="恢复默认" disabled={disabled} onClick={() => ask(defaultOf(id))} />}
            {also && <How parts={[also, '或']} />}
            <button
              ref={button}
              type="button"
              className="key-field part-focus"
              disabled={disabled}
              aria-label={`${action.name}，${combo ? textOf(combo) : '未设置'}，更改`}
              onClick={(event) => {
                byKeyboard.current = event.detail === 0;
                event.currentTarget.blur();
                if (document.activeElement instanceof HTMLElement) document.activeElement.blur();
                leave({ at: 'recording', held: [], no: null });
              }}
            >
              {combo ? <Keys keys={keysOf(combo)} /> : <span className="key-none">未设置</span>}
            </button>
          </>
        )}
        {step.at === 'recording' && (
          <>
            <span className="key-hint" role="status" data-tone={step.no ? 'error' : undefined} title={step.no ?? undefined}>
              {step.no ?? '按 Esc 取消'}
            </span>
            <span className="key-ask" data-held={step.held.length > 0 ? '' : undefined}>
              {step.held.length > 0 ? step.held.map((key) => <Glyph key={key} of={key} />) : '请按下新的快捷键'}
            </span>
          </>
        )}
        {step.at === 'taken' && (
          <>
            <span className="key-hint" role="status" title={`已用于「${step.other.name}」`}>
              已用于「{step.other.name}」
            </span>
            <Keys keys={keysOf(step.combo)} />
            <Button size="sm" className="key-cancel" onClick={() => finish('cancelled')}>
              取消
            </Button>
            <Button size="sm" variant="primary" autoFocus onClick={() => replace(step.combo, step.other)}>
              替换
            </Button>
          </>
        )}
      </div>
    </div>
  );
}
