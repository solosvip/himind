// 小面板里一根茎怎么画：从主题那片叶子的柄上下来，经过每一句的叶柄。节和节之间往左微微鼓出去，像一枝，不是一条竖线。
/** 鼓出去多少 */
const BOW = 1.6;

/** x 是茎在哪儿，at 是一节一节的高低（头一个是主题那片叶子的柄）；不到两节的没有茎 */
export function stemOf(x: number, at: readonly number[]): string {
  const [from, ...rest] = at;
  if (from === undefined || !rest.length) return '';
  let path = `M${x} ${from}`, y = from;
  for (const next of rest) {
    const third = (next - y) / 3;
    path += `C${x - BOW} ${y + third} ${x - BOW} ${next - third} ${x} ${next}`;
    y = next;
  }
  return path;
}
