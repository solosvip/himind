// 互动数怎么写（照新原型和 X 的写法）：一万以上写「几万」（十万以上不带小数），一千以上加千位逗号，其余照写。
export function countText(n: number): string {
  if (n >= 10_000) return `${(n / 10_000).toFixed(n >= 100_000 ? 0 : 1).replace(/\.0$/, '')}万`;
  if (n >= 1000) return n.toLocaleString('en-US');
  return String(n);
}
