// 把名字拼进句子时，中文和英文字母之间空一格（DESIGN.md「字」的写法统一，照新原型 基础.js 的 pangu）：
// 「在X里搜」写成「在 X 里搜」。数字不管（「10月17日」照旧不空），已经空了的不多加。
const LETTER_HAN = /([A-Za-z])(?=[一-鿿])/g;
const HAN_LETTER = /([一-鿿])(?=[A-Za-z])/g;

export const pangu = (text: string) => text.replace(LETTER_HAN, '$1 ').replace(HAN_LETTER, '$1 ');
