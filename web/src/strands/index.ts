// 知识库的线、叶子和点（知识库重做「看」那一块）：长什么样、怎么画在画布上、怎么从一页走到另一页。
// 哪一页有什么线由那一页自己算好交过来（Scene）；这里不认识收藏、主题，只管画和走。对外只有这一个入口。
export { clamp, mix, pointOn, POINTS } from './lib/curve';
export type { Path } from './lib/curve';
export { leafPath, veinPath } from './lib/leafShape';
export { LeafMark } from './lib/LeafMark';
export { EMPTY_SCENE, movedScene } from './lib/scene';
export type { Dot, Ink, Leaf, Moment, Scene, Strand } from './lib/scene';
export { drawDot, drawLeaf, drawStrand, fitCanvas, paint } from './lib/draw';
export { ease, tween } from './lib/tween';
export type { Move, Tween } from './lib/tween';
export { measureLetters } from './lib/letters';
export type { Letter } from './lib/letters';
