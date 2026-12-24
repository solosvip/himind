// 从主题页回一条收藏时标哪一句：先看前面的说法（选中那句排第一个）在这条收藏里引的原话。
import type { Claim, Quote } from '../../bridge';

/** 原话现在的样子；原文里已经找不到的没法标 */
export const quoteText = (quote: Quote): string | undefined => (quote.state === 'missing' ? undefined : (quote.now ?? quote.text));

/** item 是收藏的 key */
export function quoteIn(claims: readonly (Claim | undefined)[], item: string): string | undefined {
  for (const claim of claims) {
    for (const support of claim?.supports ?? []) {
      if (support.item !== item) continue;
      for (const quote of support.quotes) {
        const text = quoteText(quote);
        if (text) return text;
      }
    }
  }
  return undefined;
}
