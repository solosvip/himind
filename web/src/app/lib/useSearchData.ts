// 底下那个框能挑的（第 18 张工单）：收过东西的来源（照侧栏的顺序）、分类、作者，和它们的名字。从外壳已经要到的那几份里拿，不另外问后台；
// 打开了语义搜索没有（搜索第 05 张）另外问（useSemanticOn）。
// 作者带着是哪个来源的：平常是这个来源的；全部来源一起搜的结果页（搜索第 08 张）是各个有作者的来源的，另外要（useEveryAuthor）。
import { useMemo } from 'react';
import { useEveryAuthor, type Authors } from '../../authors';
import type { WindowShell } from '../../bridge';
import { categoryPath, type Categories } from '../../categories';
import { KB } from '../../nav';
import type { PickData, PickNames } from '../../search';
import { ALL_SOURCES, SOURCES, sourceById } from '../../sources';
import { useSemanticOn } from './useSemanticOn';

export function useSearchData(
  shell: WindowShell, collected: ReadonlySet<string>, categories: Categories, authors: Authors, source: string,
): { data: PickData; names: PickNames; local: boolean } {
  const meaning = useSemanticOn(shell), semantic = meaning !== null;
  const all = source === ALL_SOURCES.id;
  const every = useEveryAuthor(shell, all ? SOURCES.filter((one) => collected.has(one.id) && one.authorTitle !== undefined).map((one) => one.id) : null);
  const data = useMemo(
    () => ({
      sources: SOURCES.filter((one) => collected.has(one.id)).map((one) => ({ id: one.id, name: one.name, hasAuthors: one.authorTitle !== undefined })),
      categories: categories.all ?? [],
      authors: all ? every : (authors.list ?? []).map((author) => ({ source, author })),
      semantic,
    }),
    [collected, categories.all, authors.list, source, semantic, all, every],
  );
  const names = useMemo(
    () => ({
      source: (id: string) => (id === KB ? KB : sourceById(id)?.name),
      category: (id: number) => {
        const one = categories.byId.get(id);
        return one && categoryPath(one, categories.all ?? []);
      },
      author: (id: string) => (all ? every.find((one) => one.author.id === id)?.author : authors.byId.get(id))?.name,
    }),
    [categories.byId, authors.byId, all, every],
  );
  // local：用的是本机那个模型，图片、视频也搜得到
  return { data, names, local: meaning === 'local' };
}
