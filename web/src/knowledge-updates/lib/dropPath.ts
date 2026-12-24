// 最近更新那根线的形状（定稿 走向一.html）：从选中那一条左边出来，沿着栏边往下，落进土里那一点。只有计算。
import { mix, POINTS } from '../../strands';

type Point = readonly [x: number, y: number];

/** border 是树和那一栏中间那条线的横坐标；回线的骨架 */
export function dropPath([x0, y0]: Point, border: number, [x, y]: Point): number[] {
  const edge = border + 4;
  // 起点比土还低的（窗口矮、滚到下面）：先抬起来再落下去
  const low = y0 > y - 112;
  const end = y - (low ? 88 : 104);
  const from = low ? mix(y0, end, 0.3) : Math.min(y0 + 60, mix(y0, end, 0.45));
  const bend = low ? mix(y0, end, 0.12) : Math.min(y0 + 22, mix(y0, end, 0.2));
  const down = Array.from({ length: POINTS - 8 }, (_, i): Point => {
    const t = i / (POINTS - 9);
    return [mix(edge - 8, mix(edge, x, 0.12), t), mix(from, end, t)];
  });
  // 第二点一定在起点左边：起点离栏边近时，照定稿那个数会先往右拱一下
  const way: Point[] = [[x0, y0], [Math.min(edge + 10, x0 - 5), y0], [edge - 6, bend], ...down,
    [mix(edge, x, 0.3), y - 66], [mix(edge, x, 0.72), y - 46], [x + 5, y - 30], [x, y - 14], [x, y]];
  return way.flat();
}
