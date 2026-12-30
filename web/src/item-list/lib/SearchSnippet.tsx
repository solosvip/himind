// 搜索结果里行上看不到搜到的词时，露出的「搜到的那句」（待定第 44 张）：小字、灰色、左边一条竖线，最多两行，词照样标黄。
// 推文那一行放在正文下面，文章那一行放在摘要下面。要不要露：先照字估（snippetWanted.ts，估行高也用它），
// 画出来以后量搜到的词有没有一处看得见（hitSeen：收起来的那几行挡住的不算），这一行宽度变了再量。改了样子，rowHeight.ts 里估的高照着改。
import { useLayoutEffect, useState, type RefObject } from 'react';
import type { Item } from '../../bridge';
import { Marked } from '../../parts';
import { hitSeen } from './snippetWanted';

export function SearchSnippet({ text, marks }: { text: string; marks?: readonly string[] }) {
  return (
    <p className="item-row-snippet" data-drag-hold="">
      <Marked text={text} words={marks} />
    </p>
  );
}

/** 这一行要露的那句；guess 是照字估的，body 是行里放字的那一块，layout 变了（展开、收起）要重量 */
export function useSnippet(item: Item, marks: readonly string[] | undefined, body: RefObject<HTMLElement | null>, guess: boolean, layout: unknown = null): string | undefined {
  /** 量出来的：行上看不到搜到的词；还没量过、行上没有标黄的是 null */
  const [unseen, setUnseen] = useState<boolean | null>(null);
  useLayoutEffect(() => {
    const el = body.current;
    if (!marks?.length || !item.snippet || !el) return setUnseen(null);
    // 宽度变了要重量：搜索结果先占满一栏、接着打开详情变窄，原来收着的 8 行里放得下的词就挤到收起来的那部分去了
    const said = item.snippet;
    const measure = () => {
      const seen = hitSeen(el, said);
      setUnseen(seen === null ? null : !seen);
    };
    measure();
    const resized = new ResizeObserver(measure);
    resized.observe(el);
    return () => resized.disconnect();
  }, [item.snippet, item.lead, marks, body, layout]);
  return (unseen ?? guess) ? item.snippet : undefined;
}
