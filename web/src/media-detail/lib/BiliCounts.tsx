// 哔哩哔哩视频简介下面数字那一行（哔哩哔哩这条线第 07 张）：发布那天 · 几次播放 · 点赞 · 投币 · 收藏，保存那一刻哔哩哔哩上写的，和 YouTube 的一个样子。
import type { VideoCounts } from '../../bridge';
import { countText } from '../../shared';
import { CountsLine } from '../../tweet-detail';

export function BiliCounts({ publishedAt, counts }: { publishedAt: Date | null; counts: VideoCounts }) {
  const n = (value: number | null) => (value === null ? null : countText(value));
  return (
    <CountsLine
      className="vd-counts"
      tip="收藏时哔哩哔哩上的数字"
      publishedAt={publishedAt}
      counts={[
        [n(counts.views), '次播放'],
        [n(counts.likes), '点赞'],
        [n(counts.coins), '投币'],
        [n(counts.favorites), '收藏'],
      ]}
    />
  );
}
