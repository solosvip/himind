// 「更换图片」那块小面板里怎么摆（提示词第 13 张）：一排一样高、左右顶到边（和图片墙同一套排法），一格露整张图上的哪一块。只算数，不碰页面。
// - 图不多、一排放得下的：排一排，照最高的高，面板跟着收窄。
// - 放不下的：从高到矮一档档试，挑不用滚就看得全的最高一档；最矮一档也看不全的，照最矮的排，自己滚。
import type { PictureChoice } from '../../bridge';
import { layoutPhotos, shownRatio, type PhotoSize, type PhotoWall } from '../../long-list';

export interface SwapRoom {
  /** 最宽、不滚最多多高 */
  width: number;
  height: number;
  /** 一排图最矮、最高 */
  least: number;
  most: number;
  gap: number;
}

export interface SwapRows extends PhotoWall {
  /** 真用了多宽 */
  width: number;
}

const STEP = 8;
/** 图片墙把很小的图不放大、四周垫底；这里是挑图，一律铺满：宽高按比例放大了再给它 */
const BIG = 1000;

/** 一格露的是整张上的哪一块 */
const partOf = ({ tile, width, height }: PictureChoice) => tile ?? { x: 0, y: 0, width, height };
const sizeOf = (one: PictureChoice): PhotoSize => {
  const { width, height } = partOf(one);
  return { w: width * BIG, h: height * BIG };
};

export function swapRows(choices: readonly PictureChoice[], { width, height, least, most, gap }: SwapRoom): SwapRows {
  const sizes = choices.map(sizeOf), spec = { gap, head: 0, between: 0 };
  const lay = (wide: number, target: number, cuts?: [number, number][]) => ({ ...layoutPhotos(sizes, wide, { target, cuts }, spec), width: wide });
  const row = Math.round(sizes.reduce((sum, one) => sum + shownRatio(one) * most, gap * (sizes.length - 1)));
  if (row <= width) return lay(row, most, [[0, sizes.length]]);
  for (let target = most; target > least; target -= STEP) {
    const wall = lay(width, target);
    if (wall.height <= height) return wall;
  }
  return lay(width, least);
}

/** 整张画多大，露出来的那一块从它的哪儿起 */
export interface Crop {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 那一块正好铺满 wide × high 的一格；比例差一点的左右匀着裁、上下从底下裁（太长的只露上半截） */
export function cropOf(choice: PictureChoice, wide: number, high: number): Crop {
  const part = partOf(choice), scale = Math.max(wide / part.width, high / part.height);
  return { x: part.x * scale + (part.width * scale - wide) / 2, y: part.y * scale, width: choice.width * scale, height: choice.height * scale };
}
