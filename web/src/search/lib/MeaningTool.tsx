// 搜到的那一页工具栏上的「搜什么」（搜索第 05、07 张，打开了语义搜索时有）：文字、图片、视频、全部，含不含评论。换一样当场重排，还是这一页。
// 图片、视频后面写这个范围里能搜的几条，是 0 的灰着，菜单底下写为什么、点了去设置哪一页（怎么写在 meaning.ts）。
// 用着接口的向量模型时（待定第 303 张）只搜得了字：不列图片、视频、全部，只剩「含评论」，底下写要搜画面得用本地模型。
// 挑着的那一种数出来是 0 了（换了范围）：退回「文字」。只放了条件没打字的按时间列，用不上它，不出来。
import { useEffect, useState } from 'react';
import type { Shell } from '../../bridge';
import { Icon } from '../../icons';
import { navReplace, searchPage, searchText, type Page } from '../../nav';
import { CapButton, Capsule, openMenu } from '../../parts';
import { askedSource } from '../../sources';
import { mediaHints, usableWhat, whatOptions, WORDS_ONLY, type Counted } from './meaning';
import { readQuery, searchFilter, writeQuery, type SearchQuery } from './query';
import './meaningTool.css';

export interface MeaningToolProps {
  shell: Shell;
  /** 搜到的那一页 */
  page: Page;
  openTab(tab: string): void;
  /** 用的是本机那个模型：图片、视频画面也搜得到 */
  local: boolean;
}

export function MeaningTool({ shell, page, openTab, local }: MeaningToolProps) {
  const query = readQuery(searchText(page) ?? ''), what = query.what ?? '文字';
  const counts = useMediaCounts(shell, query, page.source, local), usable = local ? usableWhat(what, counts) : '文字';
  const change = (next: Partial<SearchQuery>) => navReplace(searchPage(page.source, writeQuery({ ...query, what, ...next })));
  useEffect(() => {
    if (usable !== what) change({ what: usable });
  }, [usable, what]);
  if (!query.q) return null;
  const kinds = !local ? [] : [
    ...whatOptions(counts).map(({ value, count, disabled }) => ({
      label: value, radio: true, checked: value === what, value: count, disabled, onSelect: () => change({ what: value }),
    })),
    { kind: 'separator' } as const,
  ];
  const menu = (at: HTMLElement) =>
    openMenu(at, [
      ...kinds,
      { label: '含评论', checked: query.comments, onSelect: () => change({ comments: !query.comments }) },
      ...(local ? mediaHints(counts) : [WORDS_ONLY]).flatMap(({ text, action, tab }) => [
        { kind: 'separator' } as const,
        { label: action, detail: text, onSelect: () => openTab(tab) },
      ]),
    ], { align: 'end' });
  return (
    <Capsule className="search-what">
      <CapButton label="搜索内容" aria-haspopup="menu" data-on={what !== '文字' || query.comments || undefined} onClick={(event) => menu(event.currentTarget)}>
        <span>{query.comments ? `${what}、评论` : what}</span>
        <Icon name="chevronD" size="sm" />
      </CapButton>
    </Capsule>
  );
}

/** 这个范围里有几条能搜（不看打的字）；不搜画面的不去数 */
function useMediaCounts(shell: Shell, query: SearchQuery, page: string, wanted: boolean): Counted {
  const scope = {
    source: askedSource(page),
    category: query.category ?? undefined,
    author: query.author ?? undefined,
    search: searchFilter({ ...query, q: '' }, new Date()),
    comments: query.comments,
  };
  const key = JSON.stringify([page, query.category, query.author, query.time, query.comments]);
  const [counted, setCounted] = useState<{ key: string; counts: Counted } | null>(null);
  useEffect(() => {
    if (!wanted) return;
    let alive = true;
    void shell.semanticMedia(scope).then((result) => {
      if (alive) setCounted({ key, counts: result.ok ? result.value : 'failed' });
    });
    return () => {
      alive = false;
    };
  }, [key, wanted]);
  return counted?.key === key ? counted.counts : 'counting';
}
