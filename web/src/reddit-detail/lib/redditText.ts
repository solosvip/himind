// Reddit 帖子详情里要算的几样字（Reddit这条线第 02 张）：原帖一段段并回一篇 Markdown、赞同比例怎么写。
import type { Article } from '../../bridge';

/** 后台照空行分好的一段段（翻译按段对）并回一篇；不是字的段（图、分隔线）不会有，有也跳过 */
export function bodyMarkdown(article: Article | null): string {
  if (!article) return '';
  return article.blocks.flatMap((block) => ('text' in block && block.text.trim() !== '' ? [block.text] : [])).join('\n\n');
}

/** 0.95 → 「95%」；页面上就是整数百分比 */
export const ratioText = (ratio: number) => `${Math.round(ratio * 100)}%`;
