// 一条收藏给了很多条的，在页上收成一格「合集」（提示词第 07 张）。哪些算是后台定的（collection 写着合集的名字）；窗口照「类、出处、名字」认是同一个。
// 用户自己放进哪个分类的不收在里面，在那一组里自己占一格；只剩一条的照平常画。文字的一格就是原文，收起来反而看不见，都不收。
import type { Prompt } from '../../bridge';

export interface Bundle {
  /** 认它用的：重新要来一份、少了几条，还是它 */
  key: string;
  name: string;
  /** 照原文的先后，至少两条 */
  prompts: readonly Prompt[];
}

/** 摆在页上的一格：一条提示词，或者收着的一个合集 */
export type Shelved = Prompt | Bundle;

export const isBundle = (one: Shelved): one is Bundle => 'prompts' in one;

/** 在哪个合集里；不在的是 null */
export const bundleOf = ({ kind, url, collection, filed }: Prompt): string | null =>
  (collection && !filed && kind !== 'text' ? `${kind} ${url} ${collection}` : null);

/** 收成一格格，照原来的先后：一个合集排在它头一条那儿 */
export function bundled(prompts: readonly Prompt[]): readonly Shelved[] {
  const all = new Map<string, Prompt[]>();
  for (const one of prompts) {
    const key = bundleOf(one);
    if (key !== null) all.set(key, [...(all.get(key) ?? []), one]);
  }
  if (!all.size) return prompts;
  return prompts.flatMap((one): Shelved[] => {
    const key = bundleOf(one), its = key === null ? undefined : all.get(key);
    if (key === null || !its || its.length < 2) return [one];
    return its[0] === one ? [{ key, name: one.collection!, prompts: its }] : [];
  });
}

/** 一格里的提示词：合集是里面全部 */
export const inside = (one: Shelved): readonly Prompt[] => (isBundle(one) ? one.prompts : [one]);
