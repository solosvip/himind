/** 一回的选择怎么分行：都是两三个字的排在一行，不然一行一个 */
export const packed = (texts: readonly string[]): readonly string[] => (texts.length && texts.every((one) => one.length <= 8) ? [texts.join('、')] : texts);
