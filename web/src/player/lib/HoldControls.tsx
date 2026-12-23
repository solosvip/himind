// 正在用控制栏就不收（待定第 26 张，2026-11-30 用户定）：Video.js 只看鼠标动没动，停在喇叭、进度条上两秒也照收。
// 鼠标停在控制栏或浮出来的音量条上、拖着进度或音量、「⋯」的菜单开着、用 Tab 走在里面时，跟它要一把「不收」的锁；
// 用完还了锁，它重新数两秒；是用鼠标收的尾、鼠标已经不在画面里，就马上收（停着的不收，归它管）。
// 鼠标点开的菜单按 Esc 关掉，焦点会落回「⋯」上，那不算键盘走在里面，照样数两秒。
import { selectControls, usePlayer } from '@videojs/react';
import { useEffect, type RefObject } from 'react';

const USING = ':is([aria-expanded="true"], [data-dragging])';

export function HoldControls({ bar }: { bar: RefObject<HTMLElement | null> }) {
  const { requestControlsLock: hold, toggleControls: toggle } = usePlayer(selectControls) ?? {};
  useEffect(() => {
    const el = bar.current;
    const box = el?.closest('.player');
    if (!el || !box || !hold || !toggle) return;
    let release: (() => void) | null = null;
    let at: { x: number; y: number } | null = null;
    let tabbed = false; // 用 Tab 走到的
    let typing = false; // 最后一下是键盘
    let area = box.getBoundingClientRect();
    // 菜单可能盖在画面上：照鼠标的位置算在不在画面里，不看它底下是谁。
    // 画面的位置鼠标动的时候就量好：离开那一下再量，音量条会先单独收起来，跟不上控制栏
    const inside = () => at !== null && at.x >= area.left && at.x < area.right && at.y >= area.top && at.y < area.bottom;
    const leave = () => {
      if (!typing && !inside()) toggle(false);
    };
    const look = (event?: unknown) => {
      if (event instanceof PointerEvent) at = { x: event.clientX, y: event.clientY };
      const using = el.matches(':hover') || el.querySelector(USING) !== null || (tabbed && el.querySelector(':focus-visible') !== null);
      if (using && !release) release = hold();
      if (using || !release) return;
      release();
      release = null;
      leave();
    };
    const moved = ({ clientX: x, clientY: y }: PointerEvent) => {
      at = { x, y };
      area = box.getBoundingClientRect();
    };
    const pressed = (event: PointerEvent) => {
      moved(event);
      tabbed = typing = false;
    };
    const keyed = (event: KeyboardEvent) => {
      typing = true;
      if (event.key === 'Tab') tabbed = true;
    };
    const left = () => (at = null);
    // 菜单关了焦点落回「⋯」，Video.js 会当成又来操作了：等它记完再收
    const landed = () => {
      look();
      if (!release) requestAnimationFrame(() => !signal.aborted && !release && leave());
    };
    const focused = (event: FocusEvent) => {
      // 从里面一个走到另一个：不算离开
      if (!(event.relatedTarget instanceof Node && el.contains(event.relatedTarget))) look();
    };
    const marks = new MutationObserver(look);
    marks.observe(el, { subtree: true, attributeFilter: ['aria-expanded', 'data-dragging'] });
    const page = document.documentElement;
    const off = new AbortController();
    const { signal } = off;
    window.addEventListener('pointermove', moved, { signal, capture: true, passive: true });
    window.addEventListener('pointerdown', pressed, { signal, capture: true, passive: true });
    window.addEventListener('keydown', keyed, { signal, capture: true });
    page.addEventListener('pointerleave', left, { signal });
    el.addEventListener('pointerenter', look, { signal });
    el.addEventListener('pointerleave', look, { signal });
    el.addEventListener('focusin', landed, { signal });
    el.addEventListener('focusout', focused, { signal });
    look();
    return () => {
      off.abort();
      marks.disconnect();
      release?.();
    };
  }, [bar, hold, toggle]);
  return null;
}
