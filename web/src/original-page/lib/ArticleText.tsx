// 没有原版时看的正文（公众号这条线第 18 张）：内容.md 排出来，标题、公众号和时间照文件详情的写法，左右和工具栏对齐。
// 正文也没有时只剩标题那两行，和下面「视频文字」那一行（有能转的视频才有）。
import { useMemo, type ReactNode } from 'react';
import type { Item, Shell } from '../../bridge';
import { MarkdownBody, parseMarkdown } from '../../markdown';
import { dateText } from '../../shared';
import { articleLinks } from './articleLinks';

export interface ArticleTextProps {
  item: Item;
  shell: Shell;
  text: string | null;
  below?: ReactNode;
}

export function ArticleText({ item, shell, text, below }: ArticleTextProps) {
  const doc = useMemo(() => (text === null ? null : parseMarkdown(text)), [text]);
  const facts = [item.authorName, item.publishedAt && dateText(item.publishedAt, new Date())].filter(Boolean);
  const links = useMemo(() => articleLinks(shell), [shell]);
  return (
    <article className="article-text">
      <h1 className="article-text-title" data-content="">
        {item.article?.title ?? doc?.title ?? item.lead}
      </h1>
      <div className="article-text-facts">{facts.join(' · ')}</div>
      {doc && <MarkdownBody doc={doc} links={links} />}
      {below && <div className="article-text-below">{below}</div>}
    </article>
  );
}
