/** 要花钱的按钮后面跟的「 · 约 0.24 元」（不用括号：全角括号自己带半格空，按钮两边看着不一样宽）；没填价钱的不写 */
export const priceTail = (price: number | null | undefined): string => (price === undefined || price === null ? '' : ` · 约 ${price} 元`);
