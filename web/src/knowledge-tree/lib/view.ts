// 树页和一层的页都要的几样：读令牌、量字多长、这一块有多大、从什么时候起算「最近更新」。
import { useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import type { Measure } from './arrange';
import type { Size } from './grow';
import { inksFrom, type Inks } from './picture';

/** 最近几天更新的算「最近更新」 */
const RECENT_DAYS = 3;
const DAY = 86400000;

export const sinceOf = (now: string) => new Date(Date.parse(now) - RECENT_DAYS * DAY).toISOString();

const tokenOf = (name: string) => getComputedStyle(document.documentElement).getPropertyValue(`--${name}`);

let read: Inks | null = null;
/** 画布上的颜色（从令牌读一次） */
export const inks = (): Inks => (read ??= inksFrom(tokenOf));

/** 量宋体的字有多长 */
export function useMeasure(): Measure {
  return useMemo(() => {
    const ctx = document.createElement('canvas').getContext('2d')!;
    const family = tokenOf('font-serif');
    return (text, size, strong) => {
      ctx.font = `${strong ? 900 : 400} ${size}px ${family}`;
      return ctx.measureText(text).width;
    };
  }, []);
}

/** 占满整栏的两种页上一回各多大（一层的页会滚，滚动条占地方时窄一点） */
const known: { tree?: Size; limb?: Size } = {};

/**
 * 这一块现在多大；窗口一变跟着变。whole 是占满整栏的哪种页：先照上一回的大小排，不用等量出来再排一遍；
 * 量出来不一样（窗口变过）的，画到屏幕上以前就改过来
 */
export function useSize(whole?: 'tree' | 'limb') {
  const ref = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState<Size | null>(() => (whole && (known[whole] ?? known.tree)) ?? null);
  useLayoutEffect(() => {
    const box = ref.current!;
    // 没变就还用原来那一份：换成新的，整棵树要重排一遍
    const look = () => {
      const now: Size = { width: box.clientWidth, height: box.clientHeight };
      if (whole) known[whole] = now;
      setSize((was) => (was?.width === now.width && was.height === now.height ? was : now));
    };
    const watch = new ResizeObserver(look);
    watch.observe(box);
    // 窗口拖到另一块屏幕上，精细程度变了、大小没变：也要重画，换一份新的
    let screen: MediaQueryList | null = null;
    const follow = () => {
      screen = window.matchMedia(`(resolution: ${window.devicePixelRatio}dppx)`);
      screen.addEventListener('change', redraw, { once: true });
    };
    const redraw = () => {
      setSize({ width: box.clientWidth, height: box.clientHeight });
      follow();
    };
    look();
    follow();
    return () => {
      watch.disconnect();
      screen?.removeEventListener('change', redraw);
    };
  }, [whole]);
  return [ref, size] as const;
}

export const at = (x: number, y: number): CSSProperties => ({ left: x, top: y });
