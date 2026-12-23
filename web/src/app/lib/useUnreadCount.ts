// 列表右上角「未读」后面的数字（待定第 39 张）：这一页的范围里（来源、分类、作者、搜索条件）有几条未读。
// 用户找未读数自然先看这里，不只在侧栏来源右边写。照 useTallies 的做法：一开始问一回，后台说有东西变了（存了、标了、删了）、
// 后台又在了，再问一回；一下变了好多条只问一回；没要到就留着上回的。换了一页先不写，数好了再写。
// 按意思搜、写了字的结果页（排好的一串，后台不按条件数）和废纸篓（没有筛选）不数。全部来源一起看时问后台不带来源（和列表一样）。
import { useEffect, useState } from 'react';
import type { Shell } from '../../bridge';
import { ranked, type FeedScope } from '../../item-list';
import { askedSource } from '../../sources';

/** 有东西变了以后等多久再问 */
const SETTLE_MS = 120;

export function useUnreadCount(shell: Shell, source: string, scope: FeedScope): number | null {
  const [count, setCount] = useState<number | null>(null);
  const { category, author, trash, search } = scope;
  const counted = !trash && !ranked(scope);
  useEffect(() => {
    setCount(null);
    if (!counted) return;
    let live = true;
    let timer: ReturnType<typeof setTimeout> | undefined;
    const ask = (wait: number) => {
      clearTimeout(timer);
      timer = setTimeout(
        () =>
          void shell.counts({ source: askedSource(source), filter: 'unread', category, author, search, edges: [] }).then((result) => {
            if (live && result.ok) setCount(result.value.total);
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
  }, [shell, source, category, author, search, counted]);
  return count;
}
