// 时间轴那一排柱子（GitHub这条线第 11 张，照搬 HiGitHub 的 timeline）：一个月一根，每根在哪、多宽、多高，年份写在哪。纯计算。
import { monthOf } from './timeCue';

export interface BarPlaces {
  xs: number[];
  bar: number;
}

/** 第一根贴齐左边、最后一根贴齐右边（和墙、输入框对齐），除不尽的几个像素摊进柱子之间 */
export function barPlaces(count: number, width: number): BarPlaces {
  const pitch = width / count;
  const gap = pitch >= 22 ? 6 : pitch >= 12 ? 4 : pitch >= 8 ? 2 : 1;
  const bar = Math.max(1, Math.floor((width - (count - 1) * gap) / count));
  const spare = Math.max(0, width - count * bar - (count - 1) * gap);
  const xs: number[] = [];
  for (let i = 0, x = 0; i < count; i += 1) {
    xs.push(x);
    x += bar + gap + (count > 1 ? Math.floor(spare / (count - 1)) + (i < spare % (count - 1) ? 1 : 0) : 0);
  }
  return { xs, bar };
}

/** 开方着画：点得最多的那个月不会把别的都压成一条线；有就至少看得见 */
export const barHeight = (n: number, max: number, sizes: { min: number; max: number }) =>
  n > 0 ? Math.max(sizes.min, Math.round(Math.sqrt(n / Math.max(1, max)) * sizes.max)) : 0;

/** 年份写在哪几根下面：每年一月一个；头一根不是一月的，离下一个一月够远才写 */
export function yearMarks(first: number, { xs }: BarPlaces, width: number): { x: number; year: number }[] {
  const pitch = width / Math.max(1, xs.length);
  return xs.flatMap((x, i) => {
    const month = monthOf(first + i);
    const left = 12 - month.getMonth();
    return month.getMonth() === 0 || (i === 0 && left >= 3 && pitch * left > 44) ? [{ x, year: month.getFullYear() }] : [];
  });
}

/** 鼠标在第几根上；落在两根中间的归近的那一根 */
export function barAt(x: number, { xs, bar }: BarPlaces): number {
  let best = 0;
  xs.forEach((one, i) => {
    if (Math.abs(one + bar / 2 - x) < Math.abs(xs[best]! + bar / 2 - x)) best = i;
  });
  return best;
}
