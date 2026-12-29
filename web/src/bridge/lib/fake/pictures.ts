// 假外框给的图（检查不连外网，新原型的图是网上的）：按编号画一张安静的渐变图，宽高照原图，同一个编号永远是同一张。
// 头像是一张方的，圆角由网页的头像零件来裁；图上不写字（检查截图对比时不受字体影响）。
const HUES = [212, 28, 152, 268, 190, 8, 96, 330];
/** 图里的颜色：色相、饱和度、亮度 */
const shade = (hue: number, saturation: number, lightness: number) => `hsl(${hue} ${saturation}% ${lightness}%)`; // 样式例外：假外框编的图片内容，不是界面颜色

const svg = (body: string, width: number, height: number) =>
  `data:image/svg+xml;utf8,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" width="${width}" height="${height}">${body}</svg>`)}`;

/** 上浅下深的低饱和渐变，加两团柔光，看着像照片的明暗；一张里画几块的，渐变各起各的名字 */
function scene(seed: number, width: number, height: number, id = 'g'): string {
  const hue = HUES[seed % HUES.length]!;
  const r = Math.max(width, height);
  return (
    `<defs><linearGradient id="${id}" x1="0" y1="0" x2="0.35" y2="1"><stop offset="0" stop-color="${shade(hue, 32, 82)}"/>` +
    `<stop offset="1" stop-color="${shade((hue + 24) % 360, 26, 52)}"/></linearGradient></defs>` +
    `<rect width="${width}" height="${height}" fill="url(#${id})"/>` +
    `<circle cx="${width * 0.72}" cy="${height * 0.3}" r="${r * 0.22}" fill="${shade(hue, 40, 92)}" opacity="0.55"/>` +
    `<circle cx="${width * 0.22}" cy="${height * 0.86}" r="${r * 0.34}" fill="${shade((hue + 40) % 360, 24, 40)}" opacity="0.35"/>`
  );
}

/** 一张配图 */
export const picture = (seed: number, width: number, height: number): string => svg(scene(seed, width, height), width, height);

interface Sheet {
  across: number;
  down: number;
  /** 一格多大，格子之间、四周留多少 */
  wide: number;
  high: number;
  space: number;
}

/** 一张拼图：白底上一格格配图，第 n 格和 picture(seed + n) 一样；连每一格在哪 */
export function sheet(seed: number, { across, down, wide, high, space }: Sheet) {
  const width = across * (wide + space) + space, height = down * (high + space) + space;
  const tiles = Array.from({ length: across * down }, (_, n) => ({
    x: space + (n % across) * (wide + space), y: space + Math.floor(n / across) * (high + space), width: wide, height: high,
  }));
  const drawn = tiles.map(({ x, y }, n) =>
    `<svg x="${x}" y="${y}" width="${wide}" height="${high}" viewBox="0 0 ${wide} ${high}">${scene(seed + n, wide, high, `g${n}`)}</svg>`);
  return { src: svg(`<rect width="${width}" height="${height}" fill="${shade(0, 0, 100)}"/>${drawn.join('')}`, width, height), width, height, tiles };
}

/** 一张头像：像一张虚化了的人像照片，斜着从亮到暗的低对比渐变，加一团柔光（不画人形剪影：那像「没有头像」） */
export function face(seed: number): string {
  const hue = HUES[(seed * 3) % HUES.length]!;
  return svg(
    `<defs><linearGradient id="f" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${shade(hue, 30, 76)}"/><stop offset="1" stop-color="${shade((hue + 30) % 360, 24, 46)}"/></linearGradient></defs>` +
      `<rect width="120" height="120" fill="url(#f)"/>` +
      `<circle cx="78" cy="44" r="34" fill="${shade((hue + 150) % 360, 30, 82)}" opacity="0.35"/>` +
      `<circle cx="30" cy="104" r="40" fill="${shade(hue, 20, 30)}" opacity="0.2"/>`,
    120,
    120,
  );
}
