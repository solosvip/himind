// 知识点那一页的线：一条收藏的点散到它的每一句，每句的末尾再落到它进了的那个主题上。
// 这里只算主题摆多高、线怎么走（量出来的位置由页面交进来），不碰页面。
/** 写着字的一块 */
export interface Block {
  top: number;
  height: number;
  /** 字写到最右哪儿（不是框的右边） */
  right: number;
}

export interface Sentence extends Block {
  left: number;
  /** 最后一个字后面那一点 */
  end: { x: number; y: number };
  /** 进了第几个主题；没进的不往右牵 */
  topic?: number;
  /** 这一句下面还写着的几块（条目页的原话） */
  under?: readonly Block[];
}

export interface Measured {
  /** 左边来源那一行右边的点 */
  seed: { x: number; y: number };
  says: readonly Sentence[];
  /** 每个主题名字多高 */
  topics: readonly number[];
  /** 叶子站在哪一竖排 */
  leafX: number;
  lineHeight: number;
}

export interface Woven {
  /** 每个主题名字的正中 */
  tops: number[];
  /** say 是哪一句的线，topic 是往哪个主题去的（从点散到句子的那一段没有） */
  paths: { say: number; topic?: number; d: string }[];
  /** 主题摆完最低到哪 */
  bottom: number;
}

const GAP = 8;
const n = (value: number) => Math.round(value * 10) / 10;
/** 两头水平、中间一道缓弯 */
const curve = (x0: number, y0: number, x1: number, y1: number) => `C${n(x0 + (x1 - x0) * 0.5)} ${n(y0)} ${n(x0 + (x1 - x0) * 0.4)} ${n(y1)} ${n(x1)} ${n(y1)}`;

export function weaveLines({ seed, says, topics, leafX, lineHeight }: Measured): Woven {
  // 主题站在它那几句话的中间；挤了往下让
  let bottom = -Infinity;
  const tops = topics.map((height, at) => {
    const ends = says.filter((one) => one.topic === at).map((one) => one.end.y);
    const middle = ends.length ? (ends[0]! + ends[ends.length - 1]!) / 2 : 0;
    const y = Math.max(middle, bottom + GAP + height / 2, height / 2);
    bottom = y + height / 2;
    return y;
  });
  const paths: Woven['paths'] = [];
  says.forEach((say, k) => {
    const x = say.left - 6;
    const y = say.top + 4 + lineHeight / 2;
    paths.push({ say: k, d: `M${n(seed.x)} ${n(seed.y)}${curve(seed.x, seed.y, x, y)}` });
    if (say.topic === undefined) return;
    const to = tops[say.topic]!;
    const from = say.end.y;
    // 往右走要绕开经过的那几句、连同它们下面的原话：弯从它们最靠右的地方往后
    const crossed = (one: Block) => one.top + one.height > Math.min(from, to) - GAP && one.top < Math.max(from, to) + GAP;
    const past = says.flatMap((other, i) => {
      const own = i === k ? to < from && say.height > lineHeight * 1.5 : crossed(other);
      return [...(own ? [other] : []), ...(other.under ?? []).filter(crossed)];
    });
    const bend = Math.min(leafX - GAP, Math.max(say.end.x + 24, ...past.map((one) => one.right + 14)));
    paths.push({ say: k, topic: say.topic, d: `M${n(say.end.x + 7)} ${n(from)}L${n(bend)} ${n(from)}${curve(bend, from, leafX, to)}` });
  });
  return { tops, paths, bottom: Math.max(0, bottom) };
}
