// 纸（第 1 段第 37 张工单，DESIGN.md「骨架」纸一节）：有哪几种纸、现在铺哪一种、每种调到多少，窗口照它画。对外只有这一个入口。
// 窗口的入口接上外框时 startPaper；外壳用 usePaperLook 画 .win；设置「外观」用名单、usePaperState 和 choosePaper / dragAlpha / commitAlpha。
export { alphaOf, DEFAULT_PAPER, MAX_ALPHA, MIN_ALPHA, paperById, paperLayer, PAPERS, seesThrough } from './lib/papers';
export type { Paper } from './lib/papers';
export { choosePaper, commitAlpha, dragAlpha, startPaper, usePaperState } from './lib/paperStore';
export type { PaperState } from './lib/paperStore';
export { usePaperLook } from './lib/usePaperLook';
