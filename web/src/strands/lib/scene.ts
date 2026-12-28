// 一幕：这一页上的线、叶子、土里的点，各在哪、什么颜色。每一页交出自己的一幕，停着照它画（draw.ts），换页照前后两幕走过去（tween.ts）。
// 坐标由交出它的那一页定（自己左上角是 0, 0），要放到别处用 movedScene 挪。
import { shifted, type Path } from './curve';

/** 颜色：红绿蓝，0 到 255 */
export type Ink = readonly [number, number, number];

/** 在走动的第几成到第几成之间长出来（0 到 1） */
export type Moment = readonly [number, number];

export interface Strand {
  key: string;
  /** 它归谁：主题、下级分支、分支、主干，从细到粗。换页时照它找「我是从哪根线里分出来的」 */
  kin: readonly string[];
  /** 同一根线的几个分岔写一样的，挨着排：样子一样时一笔画完，重叠的那一段不会越描越深 */
  stem?: string;
  path: Path;
  ink: Ink;
  width: number;
  alpha: number;
  /** 从左到右第几（0 到 1）：先后起步，不一起动 */
  order?: number;
  /** 换页时先尽着和它接：点名亮着的那几根 */
  lit?: boolean;
  /** 给了就是从头长出来，不从别的线里分 */
  grow?: Moment;
}

export interface Leaf {
  key: string;
  /** 它在哪几层底下：换页时上一层的一片叶子散成这一层的好几片 */
  under: readonly string[];
  x: number;
  y: number;
  radius: number;
  /** 往哪边歪，度 */
  turn: number;
  fill: Ink;
  /** 描边：没有内容的叶子只有一圈虚线 */
  edge?: Ink;
  /** 叶脉多明显（0 不画） */
  vein: number;
  alpha: number;
  order?: number;
  grow?: Moment;
}

export interface Dot {
  key: string;
  x: number;
  y: number;
  radius: number;
  fill: Ink;
  edge?: Ink;
  alpha: number;
  grow?: Moment;
}

export interface Scene {
  strands: readonly Strand[];
  leaves: readonly Leaf[];
  dots: readonly Dot[];
}

export const EMPTY_SCENE: Scene = { strands: [], leaves: [], dots: [] };

export const movedScene = (scene: Scene, dx: number, dy: number): Scene => ({
  strands: scene.strands.map((strand) => ({ ...strand, path: shifted(strand.path, dx, dy) })),
  leaves: scene.leaves.map((leaf) => ({ ...leaf, x: leaf.x + dx, y: leaf.y + dy })),
  dots: scene.dots.map((dot) => ({ ...dot, x: dot.x + dx, y: dot.y + dy })),
});
