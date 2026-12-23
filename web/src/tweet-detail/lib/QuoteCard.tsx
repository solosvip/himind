// 引用的那条推文（新原型里没有，照 X 的样子、只用令牌画，2026-11-18 AI 定）：正文下面一张细边圆角的卡片，
// 顶上小头像、名字、@账号 · 日期，下面它的正文和配图（排法和列表一样）。整张卡片点了在浏览器里打开被引用的那条。
// 从按意思搜的结果点开、命中的是引用里的图、视频（搜索第 07 张）：那一格框起来（视频写那一秒，卡片里不放，点了去 X 上看），第一次画出来时滚到这张卡片。
import type { Post } from '../../bridge';
import { Avatar } from '../../parts';
import { dateText } from '../../shared';
import { detailLost, isFocused, RichText, scrollToFocus, TweetMedia, useMediaFocus } from '../../tweet';

export function QuoteCard({ post, onOpen }: { post: Post; onOpen(url: string): void }) {
  const go = () => onOpen(post.url);
  const focus = useMediaFocus();
  const tile = post.media.findIndex((one) => isFocused(focus, one));
  return (
    <div
      ref={tile >= 0 ? (card) => scrollToFocus(focus, card) : undefined}
      className="td-quote part-focus"
      role="link"
      tabIndex={0}
      title="在浏览器打开引用的推文"
      onClick={(event) => {
        // 正文里的链接自己管
        if ((event.target as HTMLElement).closest('a')) return;
        go();
      }}
      onKeyDown={(event) => {
        if (event.key === 'Enter') go();
      }}
    >
      <div className="td-quote-head">
        <Avatar src={post.avatar} name={post.authorName} seed={post.authorHandle} size="xs" data-content="" />
        <span className="td-quote-name" data-content="">
          {post.authorName}
        </span>
        <span className="td-quote-meta">
          <span data-content="">@{post.authorHandle}</span>
          {post.publishedAt && ` · ${dateText(post.publishedAt, new Date())}`}
        </span>
      </div>
      {post.text && (
        <p className="td-quote-text" data-content="">
          <RichText text={post.text} onOpen={onOpen} />
        </p>
      )}
      <TweetMedia media={post.media.map((one) => ({ ...one, lostLabel: detailLost(one) }))} hit={tile >= 0 ? { tile, second: focus?.second ?? null } : null} />
    </div>
  );
}
