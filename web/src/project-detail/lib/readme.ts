// 说明书怎么对着项目画：开头的大标题要不要写、译文里「#某一节」跳到哪。
import { headIndex, type MdDoc } from '../../markdown';

/** 只留字母和数字，不管大小写：「Tiny Lamp」和「tiny-lamp」是同一个名字 */
const bare = (text: string) => text.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');

/** 说明书开头的大标题：就是项目名的不再写一遍（封面底下已经有了），是 null */
export const ownTitle = (title: string | null, name: string): string | null => (title && bare(title) !== bare(name) ? title : null);

/** 译文里小标题换成了中文，「#install」对不上：原文里它指第几个标题，译文里就是第几个。对不上是 null */
export function sameHead(original: MdDoc, shown: MdDoc, name: string): string | null {
  const at = headIndex(original, name);
  return original.heads.length === shown.heads.length ? (shown.heads[at]?.id ?? null) : null;
}
