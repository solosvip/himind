// 一条推文的内容（主推文、推文串里的、评论里的都用它）：正文、配图（不裁、一张张往下排，点了看大图，右键多看大图、下载、导出）、长文、引用的那条。
// 长文有正文时，推文自己那段字通常只是长文的链接，不再写（和 内容.md 一样，app/Sources/Agent/Collect/XMarkdown.swift）。
// 翻译（第 23 张工单）：详情里有译文、没切回原文的画成中文（useTranslate），正文下面那一行是「翻译」「显示原文」（TranslateLine）。
// 详情重新读过（下了、删了一张图）时告诉开着的看大图，它手里那份跟着换（下载与导出第 03 张）。
import { useEffect } from 'react';
import type { Post } from '../../bridge';
import { articleImageEntries, refreshViewer, viewArticle } from '../../viewer';
import { ArticleBody } from './ArticleBody';
import { stackRestore } from './detailRestore';
import { useDetailShell } from './detailShell';
import { PostMedia } from './PostMedia';
import { Prose } from './Prose';
import { leadOf } from './proseLead';
import { QuoteCard } from './QuoteCard';
import { TranslateLine } from './TranslateLine';
import { useTranslating } from './useTranslate';

export function PostBody({ post: stored, main = false, onOpen }: { post: Post; main?: boolean; onOpen(url: string): void }) {
  const translating = useTranslating();
  const files = useDetailShell();
  useEffect(() => {
    if (files) refreshViewer(stored, files.item);
  }, [stored, files]);
  const post = translating ? translating.view(stored) : stored;
  const article = post.article;
  const showText = post.text !== '' && !(article && article.blocks.length > 0);
  return (
    <>
      {showText && (
        <Prose
          className={main ? 'tweet-detail-text' : 'tw-text'}
          text={post.text}
          onOpen={onOpen}
          lead={main ? leadOf(post.text) : undefined}
        />
      )}
      <TranslateLine post={stored} />
      <PostMedia post={post} onOpen={onOpen} />
      {article && <ArticleBody
          article={article}
          onOpen={onOpen}
          view={{
            open: (medium, from) => viewArticle(post, medium, from, files?.item),
            entries: files ? (medium, from) => articleImageEntries(files.shell, post, medium, from, files.item) : undefined,
            restore: files ? stackRestore(files.item, files.backup) : undefined,
          }}
        />}
      {post.quote && <QuoteCard post={post.quote} onOpen={onOpen} />}
    </>
  );
}
