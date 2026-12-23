// 主推文的结尾：发布日期和查看、转帖、喜欢、回复写成一行（照新原型：不再分两行、各压一条线）；几点几分放在日期的悬停说明里。
// 样子是公用的数字那一行（CountsLine），拿不到的那一项不写。
import type { Post } from '../../bridge';
import { countText } from '../../shared';
import { CountsLine } from './CountsLine';

export function TimeRow({ post }: { post: Post }) {
  const stats = post.stats;
  const n = (value: number | null | undefined) => (value == null ? null : countText(value));
  return (
    <CountsLine
      className="td-time"
      tip="收藏时原推文的互动数"
      publishedAt={post.publishedAt}
      counts={[
        [n(stats?.views), '查看'],
        [n(stats?.reposts), '转帖'],
        [n(stats?.likes), '喜欢'],
        [n(stats?.replies), '回复'],
      ]}
    />
  );
}
