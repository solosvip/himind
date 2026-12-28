// 指着胶片时浮出来的那一格大画面，和胶片上那条白线（怎么动在 loupeMotion）。只给眼睛看：读屏念的是胶片那颗按钮自己的名字。
import { useEffect, useImperativeHandle, useRef, type Ref } from 'react';
import type { FilmPoint } from './FilmCell';
import { LoupeMotion } from './loupeMotion';
import './loupe.css';

export interface LoupeHandle {
  point(at: FilmPoint): void;
  hide(now?: boolean): void;
}

export function Loupe({ ref }: { ref: Ref<LoupeHandle> }) {
  const box = useRef<HTMLDivElement>(null), line = useRef<HTMLElement>(null), motion = useRef<LoupeMotion | null>(null);
  useEffect(() => {
    const made = (motion.current = new LoupeMotion(box.current!, line.current!));
    return () => made.quit();
  }, []);
  useImperativeHandle(ref, () => ({ point: (at) => motion.current?.point(at), hide: (now) => motion.current?.hide(now) }), []);
  return (
    <>
      <i ref={line} className="prompt-line-now" hidden aria-hidden="true" />
      <div ref={box} className="prompt-loupe" hidden aria-hidden="true">
        <img alt="" draggable={false} />
        <video muted loop playsInline preload="auto" tabIndex={-1} />
        <span />
      </div>
    </>
  );
}
