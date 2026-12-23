// X 列表里的一条推文（界面整理第 02 张，DESIGN.md「十、布局」一条露多少）：头像在左，右边从同一条线往下排四样——
// 谁和什么时候（13 灰，一行：左边名字，右边标过星的金星、分类、时间）、最要紧的那句（15 半粗，最多两行）、接着的话（15 灰，有图两行、没图三行）、图。
// 网址不混在话里，单独一行写成短的。全文、互动数、是不是译文都在详情里，这里不放、也不展开。
// 怎么从原文里挑那句、接着的话：tweet 的 gist.ts，只挑、只接，不改字。翻过的（第 23 张工单）给的是译文。
// 最上面那一行、指到时换出来的按钮和文章共用（RowHead.tsx）。
// 点头像、名字去这个作者的作者页（第 14 张工单），不打开这一条；名字悬停看得到 @账号。
// 字上写着 data-drag-hold：在字上要先按住一会儿才拖得动（拖放，免得和选字冲突）。
// 搜索结果里（marks，第 18 张工单）搜到的词标黄，搜到的是 @账号的补在名字后面；露出来的字里没有搜到的词时，下面多一小段后台给的那句（SearchSnippet，待定第 44 张）。
// 视频封面正中的播放按钮点了就在行里放（待定第 26 张），点封面别处照旧打开详情。
// 按意思搜图片、视频（hit，搜索第 07 张）：命中的那一格框起来、视频写那一秒；那张图不在行里（评论、推文串、引用里的），图下面一行 HitNote。
// 改了这里的样子，rowHeight.ts 里估的高照着改。
import { useRef } from 'react';
import type { Item, SemanticMedia } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { Avatar, Marked } from '../../parts';
import { markParts } from '../../shared';
import type { Source } from '../../sources';
import { HitNote, hitNote, listLost, TweetMedia } from '../../tweet';
import { FromSource } from './FromSource';
import { only, type RowActions } from './RowButtons';
import { gistOf } from './rowGist';
import { RowHead } from './RowHead';
import { SearchSnippet, useSnippet } from './SearchSnippet';
import { snippetWanted, tweetVisible } from './snippetWanted';

export interface TweetRowProps {
  item: Item;
  now: Date;
  actions: RowActions;
  /** 放在哪几个分类里 */
  categories: readonly ShownCategory[];
  /** 搜索结果里：要标黄的词 */
  marks?: readonly string[];
  /** 按意思搜命中的那张图、那一秒 */
  hit?: SemanticMedia;
  /** 全部来源一起搜的结果里：名字后面写它的来源 */
  from?: Source;
}

export function TweetRow({ item, now, actions, categories, marks, hit, from }: TweetRowProps) {
  // 还不知道是谁的（只存了链接）不能去作者页
  const toAuthor = item.authorId ? only(() => actions.author(item)) : undefined;
  const link = toAuthor ? '' : undefined;
  const body = useRef<HTMLDivElement>(null);
  const { lead, rest, links } = gistOf(item);
  const pictured = item.media.length > 0;
  const snippet = useSnippet(item, marks, body, snippetWanted(item, marks, tweetVisible(item)));
  // 搜到的是 @账号：平时不写，这时补在名字后面，看得出为什么搜到它
  const handleHit = !!marks?.length && markParts(item.authorHandle, marks).some((part) => part.hit);
  return (
    <>
      <Avatar
        className="item-row-avatar"
        src={item.avatar}
        name={item.authorName}
        seed={item.authorHandle}
        size="md"
        data-author-link={link}
        onClick={toAuthor}
      />
      <div ref={body} className="item-row-body">
        <RowHead
          item={item}
          now={now}
          actions={actions}
          categories={categories}
          at={item.publishedAt}
          hint={`@${item.authorHandle}`}
          toAuthor={toAuthor}
          after={from && <FromSource source={from} />}
        >
          <Marked text={item.authorName} words={marks} />
          {handleHit && (
            <>
              {' @'}
              <Marked text={item.authorHandle} words={marks} />
            </>
          )}
        </RowHead>
        {lead && (
          <p className="item-row-lead" data-drag-hold="">
            <Marked text={lead} words={marks} />
          </p>
        )}
        {rest && (
          <p className="item-row-rest" data-lines={pictured ? 2 : 3} data-drag-hold="">
            <Marked text={rest} words={marks} />
          </p>
        )}
        {links.length > 0 && (
          <p className="item-row-links">
            <Icon name="external" size="sm" />
            <span className="item-row-link">
              <Marked text={links[0]!} words={marks} />
            </span>
            {links.length > 1 && <span className="item-row-links-more">等 {links.length} 个链接</span>}
          </p>
        )}
        {snippet && <SearchSnippet text={snippet} marks={marks} />}
        <TweetMedia
          media={item.media.map((one) => ({ kind: one.kind, width: one.width, height: one.height, src: one.thumb, lostLabel: listLost(one) }))}
          hit={hit}
          play={(tile) => actions.video(item, tile)}
        />
        {hit && hitNote(hit) && <HitNote hit={hit} />}
      </div>
    </>
  );
}
