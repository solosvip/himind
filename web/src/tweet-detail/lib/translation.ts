// 详情里的翻译怎么画（第 1 段第 23 张工单）：哪几条点一次一起翻（第一条、推文串、作者补充是一组，别的评论各自一组），
// 一条还要不要翻、有没有译文，画成中文时换掉哪些字（正文、长文的标题和每一段；引用的那条跟着它外面那条）。
import { TRANSLATE_MAIN, type Detail, type Post } from '../../bridge';

/** 点一次「翻译」一起翻的那组：第一条、推文串、作者本人的评论（连回复里的） */
export function mainIds(detail: Detail): Set<string> {
  const ids = new Set([detail.root.id, ...detail.thread.map((one) => one.id)]);
  const walk = (comments: Detail['comments']) =>
    comments.forEach((one) => {
      if (one.byAuthor) ids.add(one.post.id);
      walk(one.replies);
    });
  walk(detail.comments);
  return ids;
}

/** 这一条点「翻译」时发给后台的 part */
export const partOf = (main: ReadonlySet<string>, post: Post) => (main.has(post.id) ? TRANSLATE_MAIN : post.id);

/** 这一条翻全了（翻到一半的不算） */
const whole = (post: Post) => !!post.translation && !post.translation.partial;

/** 它自己或它引用的那条是外文、还没翻全 */
export const needsTranslation = (post: Post) =>
  (post.translatable === true && !whole(post)) || (post.quote?.translatable === true && !whole(post.quote));

/** 它自己或它引用的那条有译文（翻到一半的也算：翻好的段先换上） */
export const hasTranslation = (post: Post) => !!post.translation || !!post.quote?.translation;

/** 它自己或它引用的那条翻到一半 */
export const halfTranslated = (post: Post) => !!post.translation?.partial || !!post.quote?.translation?.partial;

/** 画成中文的样子：有译文的字换成译文，没翻的段（代码、图）照原样 */
export function inChinese(post: Post): Post {
  const quote = post.quote?.translation ? inChinese(post.quote) : post.quote;
  const translation = post.translation;
  if (!translation) return { ...post, quote };
  const article =
    post.article && translation.article
      ? {
          ...post.article,
          title: translation.article.title,
          blocks: post.article.blocks.map((block, n) => {
            const text = translation.article?.blocks[n];
            return text != null && 'text' in block ? { ...block, text } : block;
          }),
        }
      : post.article;
  return { ...post, text: translation.text, article, quote };
}
