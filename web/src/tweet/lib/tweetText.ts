// 推文正文里哪些是话题、@ 谁、链接（照新原型 推特.js 的 richText）：这几样写成 X 的蓝色，别的照写。只切字，不碰页面。
export interface TextPart {
  text: string;
  link: boolean;
}

const LINKY = /(#[^\s#，。！？、]+|@\w+|https?:\/\/\S+)/g;

export function textParts(text: string): TextPart[] {
  return text
    .split(LINKY)
    .filter((part) => part !== '')
    .map((part) => ({ text: part, link: /^(#|@|https?:\/\/)/.test(part) && part.length > 1 }));
}
