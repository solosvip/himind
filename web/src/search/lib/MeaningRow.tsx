// 打开了语义搜索时搜索面板框下面那一排（搜索第 05、07 张）：搜「文字 / 图片 / 视频 / 全部」、「含评论」（默认不勾）。
// 图片、视频后面的数照面板里的条件数（来源、分类、作者、收藏时间、含不含评论；条件一变就重数，和要搜的一个范围），怎么写、灰着时说什么在 meaning.ts。
// 灰着的每句话后面一颗一段字的按钮：没下载的去设置「资料库」（下不下媒体在那里开），还在算的去「本地处理」看算到哪了；点了面板关掉。
// 挑着的那一种数出来是 0 了（换了范围）：退回「文字」。
import { useEffect, useState } from 'react';
import type { Shell } from '../../bridge';
import { navGo, SETTINGS } from '../../nav';
import { Button, CheckRow, Segmented } from '../../parts';
import { askedSource } from '../../sources';
import { mediaHints, usableWhat, whatOptions, type Counted } from './meaning';
import { resultSource, type PanelData, type PanelQuery } from './panel';
import { closeSearch } from './panelStore';
import { searchFilter, type WhatName } from './query';

export interface MeaningRowProps {
  shell: Shell;
  query: PanelQuery;
  data: PanelData;
  fallbackSource: string;
  onChange(query: PanelQuery): void;
}

export function MeaningRow({ shell, query, data, fallbackSource, onChange }: MeaningRowProps) {
  const what = query.what ?? '文字';
  const counts = useMediaCounts(shell, query, data, fallbackSource);
  const usable = usableWhat(what, counts);
  useEffect(() => {
    if (usable !== what) onChange({ ...query, what: usable });
  }, [usable, what]);
  return (
    <>
      <div className="search-meaning">
        <Segmented
          label="搜索内容"
          surface="block"
          options={whatOptions(counts)}
          value={what}
          onChange={(next: WhatName) => onChange({ ...query, what: next })}
        />
        <CheckRow className="search-comments" checked={query.comments} onChange={(comments) => onChange({ ...query, what, comments })}>
          含评论
        </CheckRow>
      </div>
      {mediaHints(counts).map((hint) => (
        <p key={hint.tab} className="search-meaning-hint" role="note">
          {hint.text}
          <Button
            variant="plain"
            size="sm"
            onClick={() => {
              closeSearch();
              navGo({ source: SETTINGS, path: [hint.tab] }, { root: true });
            }}
          >
            {hint.action}
          </Button>
        </p>
      ))}
    </>
  );
}

/** 面板里的条件对应的那个范围有几条能搜（不看打的字） */
function useMediaCounts(shell: Shell, query: PanelQuery, data: PanelData, fallbackSource: string): Counted {
  const source = askedSource(resultSource(query, data, fallbackSource));
  const scope = { source, category: query.category ?? undefined, author: query.author ?? undefined, search: searchFilter({ ...query, q: '' }, new Date()), comments: query.comments };
  const key = JSON.stringify([source, query.category, query.author, query.time, query.comments]);
  const [counted, setCounted] = useState<{ key: string; counts: Counted } | null>(null);
  useEffect(() => {
    let alive = true;
    void shell.semanticMedia(scope).then((result) => {
      if (alive) setCounted({ key, counts: result.ok ? result.value : 'failed' });
    });
    return () => {
      alive = false;
    };
  }, [key]);
  return counted?.key === key ? counted.counts : 'counting';
}
