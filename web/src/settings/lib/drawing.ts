// 图片生成模型（GitHub这条线第 09 张）的几句话怎么算：画一张大约多少钱、画出来的比例和封面差多少。
// 价钱只替用户填官方接口的：照官方公布的定价按 7.1 折成元；中转站各有各的价，由用户自己填。OpenAI 的照中等画质、1536 宽的一张算（后台就这么要）。
import { AI_MAX_PRICE, type AIDrawn } from '../../bridge';

/** 下面这张价目是哪天看的官方定价 */
export const PRICE_DAY = '2026-12-24';

const OFFICIAL: readonly { host: string; maker: string; prices: readonly [RegExp, number][] }[] = [
  { host: 'api.openai.com', maker: 'OpenAI', prices: [[/^gpt-image-2\.6/, 0.24], [/^gpt-image-2\.5/, 0.07], [/^gpt-image-2(?![.\d])/, 0.29]] },
  {
    host: 'generativelanguage.googleapis.com',
    maker: 'Google',
    prices: [[/nano-banana-(3|2\.1)/, 0.24], [/3\.1-flash-lite-image/, 0.24], [/3\.1-flash-image/, 0.48], [/3-pro-image/, 0.95], [/2\.5-flash-image/, 0.28]],
  },
];

/** 官方接口的一张大约多少钱、是谁家的价；认不出来的是 null */
export function officialPrice(url: string, model: string): { price: number; maker: string } | null {
  const host = URL.canParse(url.trim()) ? new URL(url.trim()).hostname : '';
  const known = OFFICIAL.find((one) => one.host === host);
  const price = known?.prices.find(([pattern]) => pattern.test(model.trim()))?.[1];
  return known && price !== undefined ? { price, maker: known.maker } : null;
}

/** 填的价钱：空着是 undefined（不写价钱），不是个价钱的是 null */
export function readPrice(text: string): number | undefined | null {
  const typed = text.trim();
  if (!typed) return undefined;
  const price = Number(typed);
  return Number.isFinite(price) && price >= 0 && price <= AI_MAX_PRICE ? price : null;
}

/** 按钮后面跟的「（约 0.24 元）」；没填价钱的不写 */
export const priceTail = (price: number | undefined): string => (price === undefined ? '' : `（约 ${price} 元）`);

/** 常见的比例，照它说；差得远的照宽高化简 */
const RATIOS: readonly [string, number][] = [['1:1', 1], ['4:3', 4 / 3], ['3:2', 3 / 2], ['16:9', 16 / 9], ['21:9', 21 / 9], ['3:1', 3]];

/** 画出来的不是 2:1：用作封面时裁掉哪边；就是 2:1 的（差一点点算是）是 null */
export function cropNote({ width, height }: Pick<NonNullable<AIDrawn['picture']>, 'width' | 'height'>): string | null {
  const ratio = width / height;
  if (Math.abs(ratio - 2) < 0.04) return null;
  const near = RATIOS.find(([, one]) => Math.abs(ratio - one) < 0.04)?.[0];
  return `画面比例为 ${near ?? `${width}×${height}`}，用作封面时会裁去${ratio < 2 ? '上下' : '左右'}边缘`;
}
