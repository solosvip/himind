// 几个来源的作者合在一起（搜索第 08 张：全部来源一起搜时，搜索面板的「＋作者」、结果最上面那排作者要各来源的）。
// 每个来源要一回（后台的作者名单按来源分），带着是哪个来源的；sources 是 null 时不要（不在全部来源那一页）。
// 和 useAuthors 一样：后台说有东西变了、后台又在了，等一下再要一回。
import { useEffect, useState } from 'react';
import type { Author, Shell } from '../../bridge';

const SETTLE_MS = 300;

export type SourcedAuthor = { source: string; author: Author };

export function useEveryAuthor(shell: Shell, sources: readonly string[] | null): readonly SourcedAuthor[] {
  const [all, setAll] = useState<readonly SourcedAuthor[]>([]);
  const key = sources?.join('\n') ?? null;
  useEffect(() => {
    if (key === null) return setAll([]);
    const ids = key.split('\n');
    let live = true;
    let timer: ReturnType<typeof setTimeout> | undefined;
    const ask = (wait: number) => {
      clearTimeout(timer);
      timer = setTimeout(
        () =>
          void Promise.all(ids.map((source) => shell.authors.list(source).then((result) => (result.ok ? result.value.map((author) => ({ source, author })) : [])))).then((lists) => {
            if (live) setAll(lists.flat());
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
  }, [shell, key]);
  return all;
}
