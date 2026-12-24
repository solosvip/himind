// 走过去怎么个走法：从哪一点放大缩小、哪些名字飞过去、哪些淡出淡进。只有计算。
import { inKb, type Page } from '../../nav';
import type { Letter } from '../../strands';

export type Point = readonly [number, number];
/** 一页上写着的名字：号 → 一个个字 */
export type Names = ReadonlyMap<string, readonly Letter[]>;

/** 整棵树、一处（主干、分支、下级分支）、主题这三种页画得出线和名字。知识库里别的页直接换，不然旧画白盖着等到超时 */
export const walkable = (page: Page) => inKb(page) && (page.path.length === 0 || page.path[0] === 'node' || page.path[0] === 'topic');

export interface Way {
  away?: (x: number, y: number) => Point;
  enter: 'grow' | 'away' | 'fade';
}

/** 走进去、走回来时，别的东西从那一点往外散开几倍 */
const SPREAD = 1.8;

const outward = ([fx, fy]: Point) => (x: number, y: number): Point => [fx + (x - fx) * SPREAD, fy + (y - fy) * SPREAD];

/** into 是要去的那一处在走之前那一页上的位置（走进去）；back 是走之前那一处在要到的那一页上的位置（走回来）；都没有就淡换 */
export function wayOf(into: Point | null, back: Point | null): Way {
  if (into) return { away: outward(into), enter: 'grow' };
  if (back) return { away: outward(back), enter: 'away' };
  return { enter: 'fade' };
}

/** 两页都写着、字数一样的名字飞过去；只在一页上的淡出淡进（走进去时旧名字往外散，走回来时新名字从外面聚拢） */
export function nameMoves(from: Names, to: Names, { away, enter }: Way): [readonly Letter[], readonly Letter[]][] {
  // 整个名字一起挪：一个字一个字地推，字距会被扯开
  const faded = (letters: readonly Letter[], pushed: boolean) => {
    const [first, last] = [letters[0]!, letters[letters.length - 1]!];
    const [cx, cy] = [(first.x + last.x) / 2, (first.y + last.y) / 2];
    const [x, y] = pushed && away ? away(cx, cy) : [cx, cy];
    return letters.map((letter) => ({ ...letter, x: letter.x + x - cx, y: letter.y + y - cy, alpha: 0 }));
  };
  const moves: [readonly Letter[], readonly Letter[]][] = [];
  const flown = new Set<string>();
  for (const [id, letters] of from) {
    const next = to.get(id);
    if (next && next.length === letters.length) {
      moves.push([letters, next]);
      flown.add(id);
    } else moves.push([letters, faded(letters, enter === 'grow')]);
  }
  for (const [id, letters] of to) if (!flown.has(id)) moves.push([faded(letters, enter === 'away'), letters]);
  return moves;
}
