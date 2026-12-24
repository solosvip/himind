// 每次都一样的随机数：树上每根茎高矮不齐，但同一根茎今天和明天一样高，用户记得住它在哪。

/** 一串字变成一个数 */
export const hash = (text: string): number => [...text].reduce((sum, letter) => Math.imul(sum ^ letter.charCodeAt(0), 16777619), 2166136261);

/** 从一个数起头的一串随机数（0 到 1），起头一样，后面就一样 */
export function seeded(start: number): () => number {
  let state = start;
  return () => {
    state = Math.imul(state ^ (state >>> 15), 2246822507) ^ Math.imul(state ^ (state >>> 13), 3266489909);
    state ^= state >>> 16;
    return (state >>> 0) / 4294967296;
  };
}
