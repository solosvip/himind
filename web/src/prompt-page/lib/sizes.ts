// 这一页的尺寸，从令牌读（DESIGN.md「提示词页」那一组）。样式装好以后不会变，读一次记着：
// 滚动、展开时每一帧都要用，每回现读会逼浏览器当场把样式算一遍。
import { tokenPx } from '../../parts';
import type { GridSpace } from './gridRows';

const read = new Map<string, number>();

export function px(name: `--${string}`): number {
  const known = read.get(name);
  if (known) return known;
  const size = tokenPx(name);
  read.set(name, size);
  return size;
}

/** 视频、前端那两面墙的几样空 */
export const gridSpace = (): GridSpace => ({ gutter: px('--sp-16'), foot: px('--prompt-film-foot'), cell: px('--prompt-cell-w') });
