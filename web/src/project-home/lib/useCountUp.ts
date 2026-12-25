// 数字不是一下跳过去，是数过去（照 HiGitHub）；头一回、系统开了「减少动态效果」时直接写到位。
import { useEffect, useRef, useState } from 'react';
import { reducedMotion } from '../../parts';

export function useCountUp(target: number): number {
  const [shown, setShown] = useState(target);
  const now = useRef(target);
  useEffect(() => {
    const from = now.current;
    if (from === target) return;
    const show = (n: number) => {
      now.current = n;
      setShown(n);
    };
    // 从没有到有：东西刚装好，不数
    if (reducedMotion() || from === 0) return show(target);
    const start = performance.now(), length = Math.min(420, 160 + Math.abs(target - from) * 2);
    let frame = requestAnimationFrame(function step(at) {
      const part = Math.min(1, Math.max(0, at - start) / length);
      show(Math.round(from + (target - from) * (1 - (1 - part) ** 4)));
      if (part < 1) frame = requestAnimationFrame(step);
    });
    return () => cancelAnimationFrame(frame);
  }, [target]);
  return shown;
}
