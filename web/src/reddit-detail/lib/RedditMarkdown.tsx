// 原帖、评论的字是 Markdown（Reddit这条线第 02 张：插件交页面上的那一段，后台转成 Markdown），用 markdown 模块排：
// 加粗、列表、引用、代码块（右上角「复制」）、表格照 MD 文件的排法。第一行是「# 大标题」的，MD 排版会把它当整篇的标题拿走，这里照小标题写回来。
import { useMemo } from 'react';
import { MarkdownBody, parseMarkdown, type MarkdownLinks } from '../../markdown';

export function RedditMarkdown({ text, links, className }: { text: string; links: MarkdownLinks; className: string }) {
  const doc = useMemo(() => parseMarkdown(text), [text]);
  return (
    <div className={className}>
      {doc.title && (
        <p className="rdd-md-h" data-content="">
          {doc.title}
        </p>
      )}
      <MarkdownBody doc={doc} links={links} />
    </div>
  );
}
