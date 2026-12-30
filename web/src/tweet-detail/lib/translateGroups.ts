// 评论区的「全部翻译」（Reddit这条线第 09 张；问答台 76a9 用户选了评论区标题旁加这颗，24e6 选了推特也加）：
// 评论区里还要翻的外文评论，照评论区的先后几条一组交给后台（part 是 comments:编号,…），翻好一组换一组，不用等全部翻完。
// 一组最多 GROUP_COUNT 条、GROUP_CHARS 个字：组小换得勤，看着是一条条换；组大问模型的回数少（本机 AI 工具每问一回要起一回程序）。
// 同时最多 IN_FLIGHT 组在翻。翻完这颗按钮在「全部显示原文」「全部显示译文」之间切（只这次看时，和每条下面的「显示原文」一样不存）。
import type { Detail, Post } from '../../bridge';

export const GROUP_COUNT = 5;
export const GROUP_CHARS = 1500;
export const IN_FLIGHT = 2;

/** auto：后台自己正翻着这一条，不是这颗按钮点的 */
export type AllState = 'idle' | 'running' | 'auto' | 'failed' | 'translated' | 'original';

/** 评论区那颗按钮：是什么、在翻时翻好了几条（done / total，total 是点下去那一刻要翻的条数）；problem 是后台没翻成的原因 */
export interface AllLine {
  state: AllState;
  done: number;
  total: number;
  problem?: string;
}

/** 评论区里的每一条（连回复），照评论区的先后 */
export function commentPosts(detail: Detail): Post[] {
  const walk = (list: Detail['comments']): Post[] => list.flatMap((one) => [one.post, ...walk(one.replies)]);
  return walk(detail.comments);
}

/** 照先后几条一组：一组最多 count 条、chars 个字（一条就比 chars 长的自己一组） */
export function groups(posts: readonly Post[], count = GROUP_COUNT, chars = GROUP_CHARS): string[][] {
  const out: string[][] = [];
  let now: string[] = [];
  let size = 0;
  for (const post of posts) {
    const length = post.text.length + (post.quote?.text.length ?? 0);
    if (now.length > 0 && (now.length >= count || size + length > chars)) {
      out.push(now);
      now = [];
      size = 0;
    }
    now.push(post.id);
    size += length;
  }
  if (now.length > 0) out.push(now);
  return out;
}
