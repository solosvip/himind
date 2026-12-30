// 一直是同一个函数，叫的时候用最新的那份：交给记住了样子的零件（memo），不为它重画。
import { useRef } from 'react';

export function useStable<A extends unknown[], R>(run: (...args: A) => R): (...args: A) => R {
  const latest = useRef(run);
  latest.current = run;
  return useRef((...args: A) => latest.current(...args)).current;
}
