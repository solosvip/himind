// 列表里的一篇文章、一个文件（公众号、Reddit、网页、文件，界面整理第 05 张），和推文同一副骨架（TweetRow.tsx、itemList.css）：
// 头像在左（网页是网站图标，文件是类型角标），右边从同一条线往下排——谁和什么时候（RowHead）、标题（15 半粗，最多两行）、
// 摘要（15 灰，有图两行、没图三行）、图（占满这一栏）。文件没有作者，名字那里写大小和几页。
// 正在生成阅读页的，分类的位置换成一颗呼吸的点和「正在生成阅读页」。
// 搜索结果里（marks）标题、摘要、作者名里搜到的词标黄；都看不到搜到的词时（正文里、评论里才有），下面露出后台给的那句（SearchSnippet，待定第 44 张）。
// 全部来源一起搜的结果（mixed，搜索第 08 张）里，图文、视频也用这一行（推文照推文那一行），名字后面写是哪个来源。
// 按意思搜图片、视频（hit，搜索第 07 张）：命中的那一格框起来、视频写那一秒；那张图不在行里的，图下面一行 HitNote。
// 改了这里的样子，rowHeight.ts 里估的高照着改。
import { useRef, type ReactNode } from 'react';
import type { Item, SemanticMedia } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Avatar, FileBadge, Marked, SiteIcon } from '../../parts';
import type { Source } from '../../sources';
import { HitNote, hitNote, listLost, TweetMedia } from '../../tweet';
import { FromSource } from './FromSource';
import { listFacts } from './listFacts';
import { only, type RowActions } from './RowButtons';
import { RowHead } from './RowHead';
import { SearchSnippet, useSnippet } from './SearchSnippet';
import { articleVisible, snippetWanted } from './snippetWanted';

export interface ArticleRowProps {
  item: Item;
  /** 这一条自己的来源 */
  source: Source | undefined;
  now: Date;
  actions: RowActions;
  /** 放在哪几个分类里 */
  categories: readonly ShownCategory[];
  marks?: readonly string[];
  /** 放不放图（公众号自己的列表可以选不放，articleLook.ts） */
  covers?: boolean;
  /** 在全部来源一起搜的结果里 */
  mixed?: boolean;
  /** 按意思搜命中的那张图、那一秒 */
  hit?: SemanticMedia;
}

export function ArticleRow({ item, source, now, actions, categories, marks, covers = true, mixed = false, hit }: ArticleRowProps) {
  const { title, summary, media } = listFacts(item, covers);
  const toAuthor = item.authorId ? only(() => actions.author(item)) : undefined;
  const link = toAuthor ? '' : undefined;
  const body = useRef<HTMLDivElement>(null);
  const snippet = useSnippet(item, marks, body, snippetWanted(item, marks, articleVisible(item)));
  const { file } = item;
  const board = item.article?.where;
  let face: ReactNode;
  if (file) face = <FileBadge ext={file.ext} />;
  else if (source?.bySite) face = <SiteIcon src={item.avatar} icon={source.icon} tile data-author-link={link} onClick={toAuthor} />;
  else face = <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="md" data-author-link={link} onClick={toAuthor} />;
  return (
    <>
      {face}
      <div ref={body} className="item-row-body">
        <RowHead
          item={item}
          now={now}
          actions={actions}
          categories={categories}
          at={item.savedAt}
          toAuthor={toAuthor}
          after={mixed && source ? <FromSource source={source} /> : board && <span>{board}</span>}
          busy={item.article?.generating ? '正在生成阅读页' : undefined}
        >
          {file ? [file.size, file.pages && `${file.pages} 页`].filter(Boolean).join(' · ') : <Marked text={item.authorName} words={marks} />}
        </RowHead>
        <p className="item-row-lead" data-drag-hold="">
          <Marked text={title} words={marks} />
        </p>
        {summary && (
          <p className="item-row-rest" data-lines={media.length > 0 ? 2 : 3} data-drag-hold="">
            <Marked text={summary} words={marks} />
          </p>
        )}
        {snippet && <SearchSnippet text={snippet} marks={marks} />}
        <TweetMedia
          media={media.map((one) => ({ kind: one.kind, width: one.width, height: one.height, src: one.thumb, lostLabel: listLost(one) }))}
          hit={hit}
        />
        {hit && hitNote(hit) && <HitNote hit={hit} />}
      </div>
    </>
  );
}
