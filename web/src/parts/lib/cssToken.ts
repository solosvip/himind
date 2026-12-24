// 浮层摆位置、动起来要用的令牌（DESIGN.md 令牌区 → tokens.css）：从页面上读出来，代码里不另抄一份数。
const root = () => getComputedStyle(document.documentElement);

/** 尺寸类的令牌，读成像素数（读不到是 0） */
export const tokenPx = (name: string) => parseFloat(root().getPropertyValue(name)) || 0;

/** 原样读出来的令牌（缓动曲线这种） */
export const tokenText = (name: string) => root().getPropertyValue(name).trim();

/** 动效的时长（毫秒）：t-xxx 乘整体快慢 motion-scale（减少动态效果时变小）。
 *  只认 t-xxx：样式里用的 dur-xxx 是一串算式，读出来是 0，动画一下子就跳过去了（待定第 244 张），写错了类型检查当场报 */
export const tokenMs = (name: `--t-${string}`) => tokenPx(name) * (parseFloat(root().getPropertyValue('--motion-scale')) || 1);
