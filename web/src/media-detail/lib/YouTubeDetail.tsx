// YouTube 视频的详情（YouTube这条线第 05 张）：照视频详情那一份排（VideoBody：播放区嵌官方播放器、标题、频道那一行、简介、himind 信息、文字稿），多两样——
// 外文的标题、简介点「翻译」（照 Reddit 那一套：借推文详情的 usePostFrame 向后台要这一条的详情和译文，标题和简介一回翻，字幕不翻），
// 简介下面数字那一行（发布那天 · 几次观看 · 几个赞，收藏那一刻 YouTube 上写的，和推文、Reddit 的一个样子，CountsLine）。
// 详情要到之前照列表里那一张先画，要到了再添这两行，上面的不动。
import type { Post } from '../../bridge';
import { countText } from '../../shared';
import { CountsLine, TranslateLine, usePostFrame } from '../../tweet-detail';
import { VideoBody, type VideoDetailProps } from './VideoBody';

export function YouTubeDetail(props: VideoDetailProps) {
  const frame = usePostFrame(props.shell, props.item, props.onSettings);
  const stored = frame.shown?.root ?? null;
  const shown = stored && frame.translating ? frame.translating.view(stored) : stored;
  const translated = stored !== null && frame.translating?.line(stored) === 'translated';
  const n = (value: number | null | undefined) => (value == null ? null : countText(value));
  return frame.wrap(
    <VideoBody
      {...props}
      text={{
        title: shown?.article?.title ?? null,
        summary: translated && shown ? paragraphs(shown) : null,
        after: stored && (
          <>
            <TranslateLine post={stored} />
            <CountsLine
              className="vd-counts"
              tip="收藏时 YouTube 上的数字"
              publishedAt={stored.publishedAt}
              counts={[
                [n(stored.stats?.views), '次观看'],
                [n(stored.stats?.likes), '赞'],
              ]}
            />
          </>
        ),
      }}
    />,
  );
}

/** 简介的译文：一段一段，段和段之间空一行（和后台给的简介一样按空行分段）；没翻出来的那段照原文 */
function paragraphs(post: Post) {
  return (post.article?.blocks ?? []).flatMap((one) => ('text' in one && one.text ? [one.text] : [])).join('\n\n');
}
