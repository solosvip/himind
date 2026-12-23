// 浮层摆位置、动起来要用的令牌（DESIGN.md 令牌区 → tokens.css）：从页面上读出来，代码里不另抄一份数。
const root = () => getComputedStyle(document.documentElement);

/** 尺寸类的令牌，读成像素数（读不到是 0） */
export const tokenPx = (name: string) => parseFloat(root().getPropertyValue(name)) || 0;

/** 原样读出来的令牌（缓动曲线这种） */
export const tokenText = (name: string) => root().getPropertyValue(name).trim();

/** 动效的时长（毫秒）：t-xxx 乘整体快慢 motion-scale（减少动态效果时变小） */
export const tokenMs = (name: string) => tokenPx(name) * (parseFloat(root().getPropertyValue('--motion-scale')) || 1);
