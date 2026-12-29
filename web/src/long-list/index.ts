// 长列表模块：几千行的列表只画看得见的几十行，换批、变宽、量出真实高度时眼前那一行不动，换页回来摆回看到的地方；能把某一行滚进眼里（reveal）。
// 卡片墙（CardWall，第 32 张工单）是它的瀑布流版：几列错开排，也只画看得见的那些，↑↓ 按眼睛看到的走（vertical）。对外只有这一个入口。
export { LongList } from './lib/LongList';
export type { LongListHandle, LongListProps } from './lib/LongList';
export { CardWall } from './lib/CardWall';
export type { CardWallHandle, CardWallProps } from './lib/CardWall';
// 图片墙（RowWall，图片页第 01 张）：一行行对齐、左右顶到边，能调大小；每张摆在哪在 photoRows.ts。
export { RowWall } from './lib/RowWall';
export type { RowWallProps } from './lib/RowWall';
export { evenLike, layoutPhotos, photoKind, photoStep, shownRatio, smallIn } from './lib/photoRows';
export type { PhotoBox, PhotoSize, PhotoWall, Rect } from './lib/photoRows';
export { forget as forgetPlace, recall as recallPlace, remember as rememberPlace } from './lib/memory';
