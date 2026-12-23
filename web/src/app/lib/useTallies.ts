// 各来源各几条：一共、未读、标星，每个分类几条（第 12、13 张工单，后台的 /v1/items/tallies）。侧栏来源右边的浅灰数字是未读数，
// 侧栏只列收过东西的来源也看这里。一开始问一回；后台说有东西变了（存了、标了、删了）、后台又在了，再问一回：
// 一下变了好多条（图片一张张下好）只问一回。没要到就留着上回的。
import { useEffect, useState } from 'react';
import type { Shell, Tallies } from '../../bridge';

/** 有东西变了以后等多久再问 */
const SETTLE_MS = 120;

export function useTallies(shell: Shell): Tallies | null {
  const [tallies, setTallies] = useState<Tallies | null>(null);
  useEffect(() => {
    let live = true;
    let timer: ReturnType<typeof setTimeout> | undefined;
    const ask = (wait: number) => {
      clearTimeout(timer);
      timer = setTimeout(
        () =>
          void shell.tallies().then((result) => {
            if (live && result.ok) setTallies(result.value);
          }),
        wait,
      );
    };
    ask(0);
    const off = shell.subscribe((event) => {
      if (event.type === 'changed' || (event.type === 'agent' && event.online)) ask(SETTLE_MS);
    });
    return () => {
      live = false;
      clearTimeout(timer);
      off();
    };
  }, [shell]);
  return tallies;
}
