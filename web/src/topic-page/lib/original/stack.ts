// 旁边的理由各挨着自己说的那句排；几句挨得太近、理由挤在一起的，摊开，整堆的中间对着那几句的中间。

export interface Pile {
  /** 想排在多高 */
  want: number;
  /** 占多高，下面那条空也算 */
  tall: number;
}

/** 照给的先后从上往下排，各排在多高；floor 是最高能到哪 */
export function stack(piles: readonly Pile[], floor: number): number[] {
  // sum 是各条想要的高减去它前面几条占掉的：除以几条，就是这一堆顶上该在哪
  const heaps: { top: number; tall: number; sum: number; own: Pile[] }[] = [];
  for (const pile of piles) {
    let heap = { top: Math.max(floor, pile.want), tall: pile.tall, sum: pile.want, own: [pile] };
    for (let last = heaps.at(-1); last && last.top + last.tall > heap.top; last = heaps.at(-1)) {
      heaps.pop();
      const own = [...last.own, ...heap.own], sum = last.sum + heap.sum - heap.own.length * last.tall;
      heap = { top: Math.max(floor, sum / own.length), tall: last.tall + heap.tall, sum, own };
    }
    heaps.push(heap);
  }
  return heaps.flatMap(({ top, own }) => {
    let at = top;
    return own.map(({ tall }) => (at += tall) - tall);
  });
}
