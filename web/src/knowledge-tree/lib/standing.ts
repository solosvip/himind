// 茎和名字从左往右一样样站好，再来的一样最靠左能站到哪：不碰着已经站好的任何一样。
// 越往右站，左边早就碰不着的越多，这些扔掉不再比——扔不扔，答出来的数一模一样（standing.test.ts 和跟全部比的老算法逐个对过），
// 三千个主题时排一回树快好几倍。只有计算。

/** 站好的一样占着哪：右边到哪、上下到哪，和挨着它要空几倍的空当 */
export interface Taken {
  right: number;
  top: number;
  bottom: number;
  loose: number;
}

/** 要站的一样里的一截：一半有多宽、上下到哪 */
export type Part = readonly [half: number, top: number, bottom: number];

export interface Standing {
  /** 又站好一样 */
  take(one: Taken): void;
  /** 从 from 起往右找，哪一截都不碰着谁的地方。from 只会越来越往右 */
  clear(from: number, parts: readonly Part[]): number;
}

/** gap：空当多宽；widest：后面要站的里头最宽的那一截，一半有多宽 */
export function standing(gap: number, widest: number): Standing {
  let near: Taken[] = [];
  let swept = -Infinity;
  return {
    take(one) {
      near.push(one);
    },
    clear(from, parts) {
      if (from > swept) {
        near = near.filter((one) => one.right + widest + one.loose * gap > from);
        swept = from;
      }
      let at = from;
      for (const [half, top, bottom] of parts) {
        for (const one of near) if (one.top < bottom && one.bottom > top) at = Math.max(at, one.right + half + one.loose * gap);
      }
      return at;
    },
  };
}
