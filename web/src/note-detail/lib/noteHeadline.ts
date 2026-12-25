// 图文详情里的大标题（待定第 254 张）。没起标题的，列表里的标题就是正文：详情里不再当大标题写一遍，正文自己就是。

/** 换行、空格怎么写不算差别 */
const flat = (text: string) => text.replace(/\s+/g, '');
/** 起了标题的都比这短（哔哩哔哩、小红书、抖音都是一行） */
const TITLE_MAX = 40;

/** 大标题写什么；null 是不写。text 是正文：还没要到时是 null，先看长得像不像正文，免得一段字先放大了闪一下 */
export function noteHeadline(title: string, text: string | null): string | null {
  if (text === null) return title.length > TITLE_MAX || title.includes('\n') ? null : title;
  return flat(title) === flat(text) ? null : title;
}
