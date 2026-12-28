// 题目下面那排叶子，一片最多能占多宽。几枝用同一个宽，排出来才匀；底下的字比叶子还宽的那几枝，照字的宽留。
// 交回一段样式里的算式：正文多宽由浏览器填（100cqw），取整、最宽和最窄在 topicBlocks.css 的 .tp-twig。

export interface Sprig {
  /** 几片叶子 */
  many: number;
  /** 底下那几个字占几个字宽（textWidth） */
  label: number;
}

/**
 * taken 是已经占掉的宽（枝和枝之间的空、最右边的几个字）。
 * 叶子密的几枝按叶子算，稀的按底下的字算。哪几枝算密的，要先知道一片多宽才说得准：所以从最密的一枝起一枝一枝加进来，
 * 每加一枝算一个，取最小的，正好是几枝都放得下的最大的宽。
 */
export function leafRoom(sprigs: Sprig[], taken: string): string {
  const dense = [...sprigs].sort((a, b) => b.many / b.label - a.many / a.label);
  const each = dense.map((_, i) => {
    const leaves = dense.slice(0, i + 1).reduce((sum, one) => sum + one.many, 0);
    const words = dense.slice(i + 1).reduce((sum, one) => sum + one.label, 0);
    return `(100cqw - ${taken} - ${words.toFixed(2)}em) / ${leaves}`;
  });
  return `min(${each.join(', ')})`;
}
