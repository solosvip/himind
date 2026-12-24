// 停上去多久出小卡、移开多久收：头一回等 90 毫秒，已经开着换一处 30 毫秒，移开 150 毫秒（这中间移进卡里就不收）。
import { useCallback, useEffect, useRef, useState } from 'react';

const FIRST_MS = 90;
const NEXT_MS = 30;
const LEAVE_MS = 150;

export function useHover<T extends { key: string }>() {
  const [shown, setShown] = useState<T | null>(null);
  const aim = useRef('');
  const timer = useRef(0);
  const stay = useCallback(() => window.clearTimeout(timer.current), []);
  const hush = useCallback(() => {
    stay();
    aim.current = '';
    setShown(null);
  }, [stay]);
  const point = useCallback((next: T) => {
    stay();
    if (next.key === aim.current) return;
    timer.current = window.setTimeout(() => {
      aim.current = next.key;
      setShown(next);
    }, aim.current ? NEXT_MS : FIRST_MS);
  }, [stay]);
  const leave = useCallback(() => {
    stay();
    if (aim.current) timer.current = window.setTimeout(hush, LEAVE_MS);
  }, [stay, hush]);
  useEffect(() => stay, [stay]);
  return { shown, point, leave, stay, hush };
}
