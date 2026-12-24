// 图文的详情模块：小红书、Instagram 打开以后右边那一页（图片轮播、作者、标题、正文、评论，第 1 段第 32 张工单）。对外只有这一个入口。
export { NoteDetail } from './lib/NoteDetail';
export type { NoteDetailProps } from './lib/NoteDetail';
// 一次翻一张的那一块：Reddit 几张图的帖子也用它（Reddit这条线第 03 张）
export { Carousel } from './lib/Carousel';
export type { CarouselProps } from './lib/Carousel';
export { frameRatio } from './lib/NoteDetail';
export type { NoteRestore } from './lib/noteLost';
// 图片页放大看（photo-detail）也要这一条的图和备份、原件丢了时写什么
export { useNote } from './lib/useNote';
export { lostLabel, restoreAction } from './lib/noteLost';
