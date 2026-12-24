// 互动数怎么写（照新原型和 X 的写法）：一万以上写「几万」（十万以上不带小数），一千以上加千位逗号，其余照写。
// 数和「万」之间平常不空；写在一句话里、单独占一格的（统计、知识库的条目）gap 给一个空格，和旁边的「12 个」一样。
export function countText(n: number, gap = ''): string {
  if (n >= 10_000) return `${(n / 10_000).toFixed(n >= 100_000 ? 0 : 1).replace(/\.0$/, '')}${gap}万`;
  if (n >= 1000) return n.toLocaleString('en-US');
  return String(n);
}
