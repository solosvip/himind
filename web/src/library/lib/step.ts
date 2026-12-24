// 条目页换上一条、下一条。按键归全窗口那一处认（↑↓ 和键表里的「上一条」「下一条」），认出来转到这里；开着条目页时它在这儿报到。
export type Way = 'prev' | 'next';

let turn: ((way: Way) => void) | null = null;

export function onStep(next: (way: Way) => void): () => void {
  turn = next;
  return () => {
    if (turn === next) turn = null;
  };
}

/** 窗口认出来的列表按键；不是换条的、没开着条目页的不理 */
export function stepEntry(key: string): void {
  if (key === 'next' || key === 'down') turn?.('next');
  if (key === 'prev' || key === 'up') turn?.('prev');
}
