// 正文里的出处记号 [^s…]：读一段、改一段都照这里认，和后台（app/Sources/Agent/Settle）是同一个写法。
// 号是后台随机起的，里头有数字也有字母，不要只认数字（2026-12-24：假数据的号全是数字，真库里的一个都没认出来，记号原样印在了正文里）。

/** 一个记号，括号里是说法的号 */
const ONE = String.raw`\[\^([^\]\s]+)\]`;
/** 一个或者挨着的几个 */
const SOME = String.raw`(?:\[\^[^\]\s]+\])+`;

export const marker = () => new RegExp(ONE, 'g');
/** 挨着的几个，和紧跟在后面的标点 */
export const markersWithPunctuation = () => new RegExp(`(${SOME})([，。；：、？！）」』”.,;:?!)]*)`, 'g');
/** 收尾的三个反引号后面紧跟着的几个 */
export const markersAfterFence = () => new RegExp(`^([ \\t]*\`{3,})[ \\t]*(${SOME})`, 'gm');

/** 这几个字里的记号指的是哪几条说法，照出现的先后 */
export const marked = (text: string): string[] => [...text.matchAll(marker())].map((one) => one[1]!);
