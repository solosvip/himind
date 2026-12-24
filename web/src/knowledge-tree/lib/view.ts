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

/** 这一块现在多大；窗口一变跟着变 */
export function useSize() {
  const ref = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState<Size | null>(null);
  useLayoutEffect(() => {
    const box = ref.current!;
    const look = (): Size => ({ width: box.clientWidth, height: box.clientHeight });
    // 刚盯上时浏览器会把同样的大小再报一回：没变就还用原来那一份，换成新的整棵树要重排一遍
    const watch = new ResizeObserver(() =>
      setSize((was) => {
        const now = look();
        return was?.width === now.width && was.height === now.height ? was : now;
      }),
    );
    watch.observe(box);
    // 窗口拖到另一块屏幕上，精细程度变了、大小没变：也要重画，所以这里总是换一份新的
    let screen: MediaQueryList | null = null;
    const follow = () => {
      setSize(look());
      screen = window.matchMedia(`(resolution: ${window.devicePixelRatio}dppx)`);
      screen.addEventListener('change', follow, { once: true });
    };
    follow();
    return () => {
      watch.disconnect();
      screen?.removeEventListener('change', follow);
    };
  }, []);
  return [ref, size] as const;
}

export const at = (x: number, y: number): CSSProperties => ({ left: x, top: y });
