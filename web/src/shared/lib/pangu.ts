// 把名字拼进句子时，中文和英文字母之间空一格（DESIGN.md「字」的写法统一，照新原型 基础.js 的 pangu）：
// 「在X里搜」写成「在 X 里搜」。数字不管（「10月17日」照旧不空），已经空了的不多加。
const LETTER_HAN = /([A-Za-z])(?=[一-鿿])/g;
const HAN_LETTER = /([一-鿿])(?=[A-Za-z])/g;

export const pangu = (text: string) => text.replace(LETTER_HAN, '$1 ').replace(HAN_LETTER, '$1 ');

/** 接在中文后面的一段：英文、数字打头的前面空一格（「已拆出 9 句说法」「发送给 Claude Code」），中文打头的不空 */
export const spaced = (text: string) => (/^[\x21-\x7e]/.test(text) ? ` ${text}` : text);
