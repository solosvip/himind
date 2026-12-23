// 铺满（公众号这条线第 12 张小样定的）：整个详情的底色跟着这一篇标题背后的颜色。框里报来的是浏览器算好的 rgb(…) 写法。
// 太深的不跟：himind 自己的字（原版上面那一行、下面那一块信息、工具栏）只有深色的，铺在深底上看不见，这样的照旧用窗口的纸。

/** 认得的写法：rgb(255, 255, 255)、rgba(255, 255, 255, 0.9) */
const RGB = /^rgba?\((\d{1,3}), (\d{1,3}), (\d{1,3})(?:, (0?\.\d{1,6}|1))?\)$/;
/** 亮到几成才跟：纸上的次要文字（--c-text-2-glass）在上面的对比还够 4.5 */
const LIGHT = 0.74;

/** 能当整个详情底色的回它自己（去掉透明的那一成：底下没有别的东西可透），不能的是 null */
export function pageColor(value: unknown): string | null {
  const parts = typeof value === 'string' ? value.match(RGB) : null;
  if (!parts) return null;
  const rgb = [parts[1], parts[2], parts[3]].map(Number);
  if (rgb.some((one) => one > 255)) return null;
  return luminance(rgb) >= LIGHT ? `rgb(${rgb.join(', ')})` : null; // 样式例外：拼回的是文章自己的颜色，不是界面的
}

/** 相对亮度（WCAG）：黑是 0，白是 1 */
function luminance(rgb: readonly number[]): number {
  const [r, g, b] = rgb.map((one) => one / 255).map((one) => (one <= 0.04045 ? one / 12.92 : ((one + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r! + 0.7152 * g! + 0.0722 * b!;
}
