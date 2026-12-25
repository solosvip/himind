// 首页的尺寸，从令牌读出来（DESIGN.md 的 home-…），交给排版（wallLayout.ts）和柱子（timelineBars.ts）。
import { tokenPx } from '../../parts';
import type { WallSizes } from './wallLayout';

let read: WallSizes | null = null;

/** 样式装好以后令牌不会变，读一次就够 */
export function wallSizes(): WallSizes {
  const tier = (name: 's' | 'm' | 'l') => ({
    min: tokenPx(`--home-${name}-min`), gapX: tokenPx('--sp-24'), gapY: tokenPx(`--home-${name}-gap-y`), text: tokenPx(`--home-${name}-text`),
  });
  read ??= {
    top: tokenPx('--home-wall-top'),
    heading: tokenPx('--home-heading'),
    groupGap: tokenPx('--home-group-gap'),
    labelUp: tokenPx('--home-month-up'),
    soloCover: tokenPx('--home-solo-cover'),
    soloWidth: tokenPx('--home-solo-w'),
    tiers: { s: tier('s'), m: tier('m'), l: tier('l') },
  };
  return read;
}
