// 重做封面前问的那一句（GitHub这条线第 18 张）：几张、一共约多少元、已经下过单的不再计费、正在画的不重复画。
import type { CoverQuote } from '../../bridge';
import type { ConfirmOptions } from '../../parts';
import { countText } from '../../shared';

/** 一张多少、几张一共多少（元）；小数算出来的零头去掉 */
export const totalPrice = (price: number, count: number): number => Math.round(price * count * 100) / 100;

/** 一共要排上几张（新下单的、接着取的） */
export const asked = ({ count, kept }: CoverQuote): number => count + kept;

/** name：只挑了一个时写它的名字；挑了几个的写几个（哪几个正在画，这里分不出来） */
export function coverConfirm(quote: CoverQuote, name: string | null): ConfirmOptions {
  const { count, kept, going, price, parallel } = quote;
  const many = asked(quote);
  return {
    title: name === null ? `重做 ${countText(many, ' ')} 个项目的封面？` : `重做「${name}」的封面？`,
    facts: [
      ...(count ? [['生成图片', `${countText(count, ' ')} 张`] as const] : []),
      ...(count ? [['费用', price === null ? '按接口的价格计费' : `约 ${totalPrice(price, count).toLocaleString('en-US')} 元`] as const] : []),
      ...(kept ? [['继续获取', `${countText(kept, ' ')} 张此前已提交，不再计费`] as const] : []),
      ...(going ? [['正在重做', `${countText(going, ' ')} 个，不重复生成`] as const] : []),
    ],
    detail: many > 1 && many > parallel ? `最多同时生成 ${parallel} 张。原来的封面会保留，可随时换回。` : '原来的封面会保留，可随时换回。',
    confirmLabel: '重做',
    tone: 'choice',
  };
}
