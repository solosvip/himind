// 确认框画在这一层：背后压暗、正中一块白，靠左的标题、灰底的要点块、补充一句，右下两个按钮「取消」「彻底删除」；选择框的确认按钮是强调色（confirmStore 的 tone）。
// 一打开焦点在确认的那个上（和访达一样，↩ 就删；initial 写了 'no' 的在另一个上）；Tab 在两个按钮（有勾的连着勾）之间轮着换；
// ↩ 按的是带焦点的那个，Esc 是取消；焦点在勾上时空格勾上、去掉。按钮上面的勾（confirmStore 的 check）默认不勾，勾上后确认的那个按钮换字。
// 开着时别的快捷键都不算，页面也滚不动；点背后压暗的地方不关（和 Mac 的提醒框一样，得选一个）。关掉后焦点还给打开前的地方。
import { useEffect, useLayoutEffect, useRef, useState, useSyncExternalStore, type MouseEvent } from 'react';
import { createPortal } from 'react-dom';
import { Button } from '../Button';
import { CheckRow } from '../CheckRow';
import { Facts } from '../Facts';
import { useGoneFallback } from '../useGoneFallback';
import { answerConfirm, confirmStore, goneConfirm, type OpenConfirm } from './confirmStore';
import './confirm.css';

const SCROLL_KEYS = new Set(['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'PageUp', 'PageDown', 'Home', 'End']);

export function ConfirmLayer() {
  const { open, leaving } = useSyncExternalStore(confirmStore.subscribe, confirmStore.snapshot);
  const all = open ? [...leaving, open] : leaving;
  return createPortal(
    all.map((dialog) => <ConfirmDialog key={dialog.id} dialog={dialog} leaving={dialog !== open} />),
    document.body,
  );
}

function ConfirmDialog({ dialog, leaving }: { dialog: OpenConfirm; leaving: boolean }) {
  const backdrop = useRef<HTMLDivElement>(null);
  const [checked, setChecked] = useState(false);
  // 键盘那段只在打开时接一回，勾没勾从这里读现在的
  const now = useRef(checked);
  now.current = checked;
  const button = (answer: 'yes' | 'no') => backdrop.current?.querySelector<HTMLButtonElement>(`[data-answer="${answer}"]`) ?? null;

  useLayoutEffect(() => {
    if (!leaving) button(dialog.initial)?.focus({ preventScroll: true });
  }, [leaving]);

  useGoneFallback(leaving, () => goneConfirm(dialog.id));

  useEffect(() => {
    if (leaving) {
      const was = dialog.returnFocus;
      if (was?.isConnected && (backdrop.current?.contains(document.activeElement) || document.activeElement === document.body)) was.focus({ preventScroll: true });
      return;
    }
    const key = (event: KeyboardEvent) => {
      event.stopPropagation();
      const yes = button('yes'), no = button('no');
      // 按住不放连着来的 ↩、空格不算：在菜单里按 ↩ 选「彻底删除」按得久了一点，不能连着就把确认框也按掉
      if (event.repeat && (event.key === 'Enter' || event.key === ' ')) event.preventDefault();
      else if (SCROLL_KEYS.has(event.key)) event.preventDefault(); // 背后的页面用键盘也滚不动
      else if (event.key === 'Escape') answerConfirm(false);
      else if (event.key === 'Enter' && document.activeElement === no) answerConfirm(false);
      // 焦点不在两个按钮上时（不该有这种时候），↩ 不删，焦点放回一打开时的那个
      else if (event.key === 'Enter') {
        if (document.activeElement === yes) answerConfirm(true, now.current);
        else button(dialog.initial)?.focus();
      }
      else if (event.key === 'Tab') {
        // 照摆的先后轮着走：勾、取消、确认；Shift+Tab 倒着走
        const stops = [...(backdrop.current?.querySelectorAll<HTMLElement>('[role="checkbox"], [data-answer]') ?? [])];
        const at = stops.indexOf(document.activeElement as HTMLElement);
        stops[(at + (event.shiftKey ? stops.length - 1 : 1)) % stops.length]?.focus();
      }
      else return;
      event.preventDefault();
    };
    const wheel = (event: WheelEvent) => event.preventDefault();
    const el = backdrop.current;
    window.addEventListener('keydown', key, true);
    el?.addEventListener('wheel', wheel, { passive: false });
    return () => {
      window.removeEventListener('keydown', key, true);
      el?.removeEventListener('wheel', wheel);
    };
  }, [leaving, dialog]);

  // 点按钮以外的地方：焦点不挪走（不然焦点落到页面上，↩ 就不知道按的是哪个）
  const keepFocus = (event: MouseEvent) => {
    if (!(event.target instanceof Element && event.target.closest('button'))) event.preventDefault();
  };
  const titleId = `confirm${dialog.id}-title`;
  const detailId = `confirm${dialog.id}-detail`;
  const factsId = `confirm${dialog.id}-facts`;
  return (
    <div
      ref={backdrop}
      className="confirm-backdrop"
      data-leaving={leaving || undefined}
      onMouseDown={keepFocus}
      onAnimationEnd={(event) => {
        if (leaving && event.target === event.currentTarget) goneConfirm(dialog.id);
      }}
    >
      <div
        className="confirm"
        role="alertdialog"
        aria-modal="true"
        aria-labelledby={titleId}
        aria-describedby={[(dialog.facts.length || dialog.list.length) && factsId, dialog.detail.length && detailId].filter(Boolean).join(' ') || undefined}
        data-tone={dialog.tone}
      >
        <h2 className="confirm-title" id={titleId}>
          {dialog.title}
        </h2>
        {(dialog.facts.length > 0 || dialog.list.length > 0) && <Facts rows={dialog.facts} list={dialog.list} more={dialog.more} id={factsId} />}
        {dialog.detail.length > 0 && (
          <div className="confirm-detail" id={detailId}>
            {dialog.detail.map((line) => (
              <p key={line}>{line}</p>
            ))}
          </div>
        )}
        {dialog.check && (
          <div className="confirm-check">
            <CheckRow kind="inline" checked={checked} onChange={setChecked}>
              {dialog.check.label}
            </CheckRow>
          </div>
        )}
        <div className="confirm-actions">
          <Button data-answer="no" onClick={() => answerConfirm(false)}>
            {dialog.cancelLabel}
          </Button>
          <Button variant={dialog.tone === 'choice' ? 'primary' : 'danger'} data-answer="yes" onClick={() => answerConfirm(true, checked)}>
            {(checked && dialog.check?.confirmLabel) || dialog.confirmLabel}
          </Button>
        </div>
      </div>
    </div>
  );
}
