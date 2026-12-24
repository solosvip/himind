// 图片页放大看的模块（图片页第 01 张）：点墙上一张，从那一格长大占满这一栏，Esc、点一下缩回那一格。
// PhotoStage 是放图的那一层；PhotoFacts 是最底下那一条左头写的名字、尺寸、日期。对外只有这一个入口。
export { PhotoStage } from './lib/PhotoStage';
export type { PhotoStageHandle, PhotoStageProps } from './lib/PhotoStage';
export { PhotoFacts } from './lib/PhotoFacts';
