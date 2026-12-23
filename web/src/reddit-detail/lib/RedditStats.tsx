// 原帖下面数字那一行（Reddit这条线第 02 张，照第 01 张的小样）：发帖那天 · 赞 · 赞同比例 · 评论，样子是推文详情那份公用的（CountsLine）；
// 几点几分放在日子的悬停说明里，拿不到的那一项不写，挤不下时只在「·」处折行。都是收藏那一刻 Reddit 页面上写的。
import type { Post } from '../../bridge';
import { countText } from '../../shared';
import { CountsLine } from '../../tweet-detail';
import { ratioText } from './redditText';

export function RedditStats({ post, ratio }: { post: Post; ratio: number | null }) {
  const n = (value: number | null | undefined) => (value == null ? null : countText(value));
  return (
    <CountsLine
      className="rdd-stats"
      tip="收藏时 Reddit 上的数字"
      publishedAt={post.publishedAt}
      counts={[
        [n(post.stats?.likes), '赞'],
        [ratio !== null ? ratioText(ratio) : null, '赞同'],
        [n(post.stats?.replies), '评论'],
      ]}
    />
  );
}
