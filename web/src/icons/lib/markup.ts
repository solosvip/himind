// 一个图标写成一段 svg 字，拼进别的图里用（projects 的星图是一张图，里面放不了 <Icon>）：
// 占 side × side 的一格，图标在正中，和 <Icon> 一样照点号 pt 定大小、线宽。
import { categorySymbols } from './categorySymbols';
import type { CategoryIconName, IconName } from './Icon';
import { logos, logoStroke, logoUnit, symbols } from './symbols';

export interface MarkupBox {
  x: number;
  y: number;
  side: number;
  pt: number;
  color: string;
}

export function iconMarkup(name: IconName, { x, y, side, pt, color }: MarkupBox): string {
  const place = (w: number, h: number) => {
    const fit = Math.min(1, side / w, side / h);
    const [width, height] = [w * fit, h * fit];
    return `x="${round(x + (side - width) / 2)}" y="${round(y + (side - height) / 2)}" width="${round(width)}" height="${round(height)}"`;
  };
  if (name in symbols || name in categorySymbols) {
    const [w, h, d] = name in symbols ? symbols[name as keyof typeof symbols] : categorySymbols[name as CategoryIconName];
    return `<svg ${place((w * pt) / 100, (h * pt) / 100)} viewBox="0 0 ${w} ${h}"><path d="${d}" fill="${color}"/></svg>`;
  }
  const own = (24 * logoUnit * pt) / 100;
  return (
    `<svg ${place(own, own)} viewBox="0 0 24 24" color="${color}" fill="none" stroke="${color}" stroke-width="${logoStroke}"` +
    ` stroke-linecap="round" stroke-linejoin="round">${logos[name as keyof typeof logos]}</svg>`
  );
}

const round = (n: number) => Math.round(n * 100) / 100;
