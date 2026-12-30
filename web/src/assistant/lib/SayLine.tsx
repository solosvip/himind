// 框里那句灰字：没打字时能做什么、在做哪一步、上一句答了什么。换的时候旧的往上走、新的从底下来；只是数字在走、换得太快，直接换。
// 读屏软件念的是输入框自己的占位字（一样的话），这里只是画出来。
import { useLayoutEffect, useRef } from 'react';
import { animate, reducedMotion, tokenMs, tokenPx, tokenText } from '../../parts';

/** 隔这么久以内又换一句，就不动了 */
const SOON = 260;
const plain = (text: string) => text.replace(/[\d/ ]/g, '');

export function SayLine({ text }: { text: string }) {
  const line = useRef<HTMLSpanElement>(null), was = useRef({ text, at: 0 });
  useLayoutEffect(() => {
    const { text: old, at } = was.current, now = performance.now(), el = line.current!;
    if (old === text) return;
    was.current = { text, at: now };
    if (now - at < SOON || plain(old) === plain(text) || reducedMotion() || !el.offsetParent) return;
    const ghost = el.cloneNode(false) as HTMLElement, rise = tokenPx('--sp-8'), easing = tokenText('--ease-out');
    ghost.textContent = old;
    el.before(ghost);
    animate(ghost, [{ opacity: 1 }, { opacity: 0, transform: `translateY(${-rise}px)` }], { duration: tokenMs('--t-swap'), easing, fill: 'forwards' })
      .finished.then(() => ghost.remove(), () => ghost.remove());
    animate(el, [{ opacity: 0, transform: `translateY(${rise}px)` }, { opacity: 1, transform: 'none' }], { duration: tokenMs('--t-control'), easing });
  }, [text]);
  return (
    <span className="askbar-says" aria-hidden="true" data-content="">
      <span ref={line} className="askbar-say">{text}</span>
    </span>
  );
}
