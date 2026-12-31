// 列表那一栏现在列的是哪一张（第 12–18 张工单）：哪一页，它的筛选（每一页各记各的）、分类、作者、废纸篓、搜索条件，
// 合成交给数据的 FeedScope。在设置、作者目录时列表还是上一张（不白白重装一遍）。
// 搜索结果页（第 18 张）：条件里的分类、作者和分类页、作者页一样交给后台，字和收藏时间放在 search 里；收藏时间照打开这一页时的日子算。
// 文件（第 33 张）：工具栏上换了按文件名排，各个文件列表都照它要（搜索结果照旧按时间）。
// 按意思搜（搜索第 05 张）：条件里写了搜什么（打开了语义搜索时面板写的）就交 meaning，有字时列表是后台排好的一串。
// 没打开语义搜索，打的是一句话时也交：照时间排的那条路要一字不差，一句话哪条里都没有（搜索第 10 张）。
import { useMemo, useRef, useState } from 'react';
import type { Binned, Filter } from '../../bridge';
import type { FeedScope } from '../../item-list';
import { authorOf, categoryOf, inArchive, inTrash, inUnsorted, pageKey, searchText, type Page } from '../../nav';
import { isSentence, readQuery, searchFilter, WHAT_WIRE, type SearchQuery } from '../../search';
import { sourceById } from '../../sources';
import { useFileSort } from './fileSort';

export interface ListPage {
  /** 这一页（pageKey） */
  key: string;
  filter: Filter | undefined;
  /** 分类页的分类（尚未归类那一页是 'none'，待定第 31 张）、作者页的作者（搜索条件里的不算） */
  category: number | 'none' | null;
  author: string | null;
  trash: Binned;
  /** 搜索结果页的条件；不是搜索结果页是 null */
  search: SearchQuery | null;
  scope: FeedScope;
  chooseFilter(next: Filter | undefined): void;
  /** 还没到的那一页先定好筛选（助手带他去「小红书里标了星的」） */
  narrow(page: string, next: Filter | undefined): void;
}

export function useListPage(page: Page, listed: boolean): ListPage {
  const [filters, setFilters] = useState<ReadonlyMap<string, Filter>>(() => new Map());
  const shown = useRef({ key: pageKey(page), page });
  if (listed) shown.current = { key: pageKey(page), page };
  const { key } = shown.current;
  const showing = shown.current.page;
  const trash: Binned = inArchive(showing) ? 'archived' : inTrash(showing);
  const category = inUnsorted(showing) ? ('none' as const) : categoryOf(showing);
  const author = authorOf(showing);
  const text = searchText(showing);
  const search = useMemo(() => (text === null ? null : readQuery(text)), [text]);
  const filter = trash ? undefined : filters.get(key);
  const byName = useFileSort() === 'name' && !search && sourceById(showing.source)?.look === 'file';
  const scope = useMemo(
    () => ({
      filter,
      category: category ?? search?.category ?? undefined,
      author: author ?? search?.author ?? undefined,
      trash: trash || undefined,
      search: search ? searchFilter(search, new Date()) : undefined,
      order: byName ? ('name' as const) : undefined,
      meaning: search?.what
        ? { comments: search.comments, what: WHAT_WIRE[search.what] }
        : search && isSentence(search.q) ? { comments: false, what: 'text' as const } : undefined,
    }),
    [filter, category, author, trash, search, byName],
  );
  const narrow = (at: string, next: Filter | undefined) =>
    setFilters((was) => {
      const now = new Map(was);
      if (next) now.set(at, next);
      else now.delete(at);
      return now;
    });
  return { key, filter, category, author, trash, search, scope, chooseFilter: (next) => narrow(key, next), narrow };
}
