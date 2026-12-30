// 提示条画在这一层（挂在 body 上，右下角）：一条来了、走了，其余几条滑到新位置，不是一下跳过去（出现、消失的东西必须动，DESIGN.md「动效」）。
// 读屏软件会念新来的那条（aria-live），焦点不被抢走。鼠标停在上面、或用键盘挪到它的按钮上时先不走（来得及看、来得及按）。
// 不写 role="status"：页面自己的状态提示（「后台没开」）用它，免得两处撞上。
import { useLayoutEffect, useRef, useSyncExternalStore, type CSSProperties } from 'react';
import { createPortal } from 'react-dom';
import { Icon } from '../../../icons';
import { Button } from '../Button';
import { tokenMs, tokenText } from '../cssToken';
import { reducedMotion } from '../motion';
import { useGoneFallback } from '../useGoneFallback';
import { goneToast, leaveToast, pauseToast, resumeToast, toastLift, toastStore, type Toast } from './toastStore';
import './toast.css';

export function ToastLayer() {
  const toasts = useSyncExternalStore(toastStore.subscribe, toastStore.snapshot);
  const lift = useSyncExternalStore(toastLift.subscribe, toastLift.get);
  const stack = useRef<HTMLDivElement>(null);
  const tops = useRef(new Map<number, number>());

  // 量每条现在在哪（不算正在动的那一段），和上次比；挪了的从原来的位置滑过去
  useLayoutEffect(() => {
    const box = stack.current;
    if (!box) return;
    const duration = tokenMs('--t-control');
    const easing = tokenText('--ease-out');
    const boxTop = box.getBoundingClientRect().top;
    const seen = new Set<number>();
    for (const el of box.querySelectorAll<HTMLElement>('.toast')) {
      const id = Number(el.dataset.id);
      const top = boxTop + el.offsetTop;
      const before = tops.current.get(id);
      // 减少动态效果时不滑，直接在新位置（位移一律改成淡入淡出，挪位置没有可淡的，第 40 张工单）
      if (before !== undefined && Math.abs(before - top) > 0.5 && !reducedMotion()) el.animate([{ transform: `translateY(${before - top}px)` }, { transform: 'none' }], { duration, easing });
      tops.current.set(id, top);
      seen.add(id);
    }
    for (const id of tops.current.keys()) if (!seen.has(id)) tops.current.delete(id);
  }, [toasts]);

  return createPortal(
    <div ref={stack} className="toasts" aria-live="polite" style={{ '--toast-lift': `${lift}px` } as CSSProperties}>
      {toasts.map((toast) => (
        <ToastBar key={toast.id} toast={toast} />
      ))}
    </div>,
    document.body,
  );
}

function ToastBar({ toast }: { toast: Toast }) {
  useGoneFallback(toast.leaving, () => goneToast(toast.id));
  // 鼠标停着、焦点在里面，有一样就先不走；两样都没了才接着数
  const held = useRef({ pointer: false, focus: false });
  const hold = (what: 'pointer' | 'focus', on: boolean) => {
    held.current[what] = on;
    if (held.current.pointer || held.current.focus) pauseToast(toast.id);
    else resumeToast(toast.id);
  };
  return (
    <div
      className="toast"
      data-id={toast.id}
      data-leaving={toast.leaving || undefined}
      data-actions={toast.actions.length > 0 || undefined}
      onPointerEnter={() => hold('pointer', true)}
      onPointerLeave={() => hold('pointer', false)}
      onFocus={() => hold('focus', true)}
      onBlur={(event) => !event.currentTarget.contains(event.relatedTarget) && hold('focus', false)}
      onAnimationEnd={(event) => {
        if (toast.leaving && event.target === event.currentTarget) goneToast(toast.id);
      }}
    >
      {toast.icon && <Icon name={toast.icon} size="md" className={toast.icon === 'check' ? 'toast-icon toast-done' : 'toast-icon'} />}
      <span className="toast-message" title={toast.message}>
        {toast.message}
      </span>
      {toast.actions.map((action) => (
        <Button
          key={action.label}
          className="toast-action"
          onClick={() => {
            leaveToast(toast.id);
            action.onClick();
          }}
        >
          {action.label}
        </Button>
      ))}
    </div>
  );
}
