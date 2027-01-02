// 「视频文字」那一行列哪些视频（视频转文字待定第 29 张）：和以前每个视频下面画转文字的范围一样——第一条、推文串、评论里的
// （各自的配图、长文的封面和插图），引用的那条不算（它画成小网格，以前也没有转文字）。
// 照后台数的第几个排（和 内容.md 的「视频文字」一节一样，从上往下）；同一个视频出现两回只列一回。
// 导出一个视频时起的名字（videoName，下载与导出第 04 张）也照这几条找：照它所在那条推文起「@账号 发布日期」，和导出图片一样。
import type { Comment, DetailMedium, DetailVideo, Detail, Post } from '../../bridge';
import { saveName } from '../../viewer';

/** 一条推文里的媒体：配图、长文的封面和插图 */
export const mediaOf = (post: Post): DetailMedium[] => [
  ...post.media,
  ...(post.article?.cover ? [post.article.cover] : []),
  ...(post.article?.blocks.flatMap((block) => (block.kind === 'media' ? [block.medium] : [])) ?? []),
];
const commentPosts = (list: readonly Comment[]): Post[] => list.flatMap((one) => [one.post, ...commentPosts(one.replies)]);
/** 第一条、推文串、评论里（连回复）的推文 */
const postsOf = (detail: Detail): Post[] => [detail.root, ...detail.thread, ...commentPosts(detail.comments)];

export function detailVideos(detail: Detail): DetailVideo[] {
  const seen = new Set<string>();
  const videos: DetailVideo[] = [];
  for (const post of postsOf(detail)) {
    for (const one of mediaOf(post)) {
      if (!one.video || seen.has(one.video.file)) continue;
      seen.add(one.video.file);
      videos.push(one.video);
    }
  }
  // 没编号的（只有一个视频）放在后面，其余照编号
  return videos.sort((a, b) => (a.number ?? Infinity) - (b.number ?? Infinity));
}

/** 导出这个视频起什么名字：「@账号 发布日期」，那条推文有几个视频时加第几个；详情还没读到、找不到这个视频写「视频」 */
export function videoName(detail: Detail | null, file: string): string {
  for (const post of detail ? postsOf(detail) : []) {
    const files = mediaOf(post).flatMap((one) => (one.video ? [one.video.file] : []));
    const n = files.indexOf(file);
    if (n >= 0) return saveName(post.authorHandle, post.publishedAt, n + 1, files.length, '视频');
  }
  return '视频';
}
