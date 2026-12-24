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

export interface Standing {
  /** 又站好一样 */
  take(one: Taken): void;
  /** 往后都从 from 往右站：早就碰不着的扔掉。from 只会越来越往右 */
  sweep(from: number): void;
  /** 从 at 起往右找，一半宽 half、高从 top 到 bottom 的一截碰不着谁的地方 */
  clear(at: number, half: number, top: number, bottom: number): number;
}

/** gap：空当多宽；widest：后面要站的里头最宽的那一截，一半有多宽 */
export function standing(gap: number, widest: number): Standing {
  let near: { right: number; top: number; bottom: number; air: number }[] = [];
  return {
    take({ right, top, bottom, loose }) {
      near.push({ right, top, bottom, air: loose * gap });
    },
    sweep(from) {
      near = near.filter((one) => one.right + widest + one.air > from);
    },
    clear(at, half, top, bottom) {
      let clear = at;
      for (const one of near) {
        const past = one.right + half + one.air;
        if (past > clear && one.top < bottom && one.bottom > top) clear = past;
      }
      return clear;
    },
  };
}
