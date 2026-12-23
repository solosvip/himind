// X 的长文（推文里带的 Article）：封面、大标题，下面一段段照原来的样子排：小标题、段落、列表、引用、代码、图、引用的推文、分隔线。
// 和 内容.md 里写的是同一份（app/Sources/Agent/Collect/XArticle.swift）。连着几条列表项并成一个列表。
// 封面和插图点了看大图（view.open，待定第 42 张），右键多「看大图」「存原尺寸图片」（view.entries，待定第 48 张），和推文里的配图一样。
// 作者贴进来的 Markdown（X 的 MARKDOWN 块，多半是 ``` 包着的代码）照 MD 文件的排法画（markdown 模块，待定第 27 张）：
// 代码块是代码框、换行缩进照原样、不染链接、左上角写语言，右上角「复制」；表格、加粗、列表也照 MD 文件排。
import { useMemo } from 'react';
import type { Article, Block, DetailMedium } from '../../bridge';
import { MarkdownBody, parseMarkdown, type MarkdownLinks } from '../../markdown';
import type { MenuEntry } from '../../parts';
import { MediaStack, RichText, shortLink, type StackRestore } from '../../tweet';
import { canView } from '../../viewer';
import { useCopy } from './copyText';
import { useVideoActions } from './videoDownload';

type Piece = { kind: 'list'; ordered: boolean; items: string[] } | Block;
/** 长文里的这张图：点了看大图（open），右键多的几项（entries） */
export interface ArticleView {
  open(medium: DetailMedium, from: HTMLElement): void;
  entries?(medium: DetailMedium, from: HTMLElement): readonly MenuEntry[];
  /** 只在备份里的（备份整理第 10 张）：替换图上「从备份恢复」 */
  restore?: StackRestore;
}
const viewOf = (medium: DetailMedium, view: ArticleView) => ({
  can: canView,
  open: (_: number, from: HTMLElement) => view.open(medium, from),
  entries: view.entries && ((_: number, from: HTMLElement) => view.entries!(medium, from)),
  restore: view.restore,
});

export function ArticleBody({ article, onOpen, view }: { article: Article; onOpen(url: string): void; view: ArticleView }) {
  const videoActions = useVideoActions();
  return (
    <div className="td-article" data-content="">
      {article.cover && <MediaStack media={[article.cover]} onOpen={onOpen} view={viewOf(article.cover, view)} videoActions={videoActions} />}
      <h2 className="td-article-title">{article.title}</h2>
      {pieces(article.blocks).map((piece, n) => (
        <ArticlePiece key={n} piece={piece} onOpen={onOpen} view={view} />
      ))}
    </div>
  );
}

function ArticlePiece({ piece, onOpen, view }: { piece: Piece; onOpen(url: string): void; view: ArticleView }) {
  const videoActions = useVideoActions();
  switch (piece.kind) {
    case 'list': {
      const items = piece.items.map((text, n) => (
        <li key={n}>
          <RichText text={text} onOpen={onOpen} />
        </li>
      ));
      return piece.ordered ? <ol className="td-article-list">{items}</ol> : <ul className="td-article-list">{items}</ul>;
    }
    case 'heading':
      return piece.level <= 1 ? <h3 className="td-article-h">{piece.text}</h3> : <h4 className="td-article-h2">{piece.text}</h4>;
    case 'quote':
      return (
        <blockquote className="td-article-quote">
          <RichText text={piece.text} onOpen={onOpen} />
        </blockquote>
      );
    case 'code':
      return <pre className="td-article-code">{piece.text}</pre>;
    case 'media':
      return <MediaStack media={[piece.medium]} onOpen={onOpen} view={viewOf(piece.medium, view)} videoActions={videoActions} />;
    case 'tweet':
      return (
        <a
          className="td-article-tweet part-focus"
          href={piece.url}
          title={piece.url}
          onClick={(event) => {
            event.preventDefault();
            onOpen(piece.url);
          }}
        >
          引用的推文：{shortLink(piece.url)}
        </a>
      );
    case 'divider':
      return <hr className="td-article-hr" />;
    case 'markdown':
      return <ArticleMarkdown text={piece.text} onOpen={onOpen} />;
    case 'paragraph':
    case 'bullet':
    case 'numbered':
      return (
        <p className="td-article-p">
          <RichText text={piece.text} onOpen={onOpen} />
        </p>
      );
  }
}

/** 作者贴进来的一段 Markdown：第一行是 # 标题的，MD 排版会把它当成整篇的标题拿走，这里照小标题写回来 */
function ArticleMarkdown({ text, onOpen }: { text: string; onOpen(url: string): void }) {
  const copy = useCopy();
  const doc = useMemo(() => parseMarkdown(text), [text]);
  // 长文里没有双链、没有可以滑过去的目录：点了不做什么（双链画得淡一些）
  const links: MarkdownLinks = { url: onOpen, noteFound: () => false, note: () => {}, section: () => {}, copy };
  return (
    <div className="td-article-md">
      {doc.title && <h3 className="td-article-h">{doc.title}</h3>}
      <MarkdownBody doc={doc} links={links} />
    </div>
  );
}

/** 连着的几条列表项并成一个列表 */
function pieces(blocks: readonly Block[]): Piece[] {
  const out: Piece[] = [];
  for (const block of blocks) {
    if (block.kind !== 'bullet' && block.kind !== 'numbered') {
      out.push(block);
      continue;
    }
    const ordered = block.kind === 'numbered';
    const last = out.at(-1);
    if (last?.kind === 'list' && last.ordered === ordered) last.items.push(block.text);
    else out.push({ kind: 'list', ordered, items: [block.text] });
  }
  return out;
}
