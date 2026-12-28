// 很长的原文先不全摆出来：开头几行、查过的话前后各两行留着，中间的收起来，写明略去多少字，点一下就在那儿展开。
import { joined } from './blocks';
import { sizeOf, type Row } from './rows';

/** 不到这么多字的整篇摆出来 */
const LONG = 1600;
/** 开头留几行，查过的话前后各留几行 */
const HEAD = 3;
const NEAR = 2;
/** 收起来还不到这么多字的，不值得多点一下 */
const LEAST = 200;

/** 挨着的几行（from 到 to，不含 to）；size 是收起来的那几行一共几个字，摆着的没有 */
export interface Part {
  from: number;
  to: number;
  size?: number;
  /** 收在里面的几截：一张长表、一段长代码只收起中间几行，上下还是一张 */
  inner?: Part[];
}

/** noted：第几行上有查过的话 */
export function foldRows(rows: readonly Row[], noted: ReadonlySet<number>): Part[] {
  const sizes = rows.map(sizeOf), sum = (from: number, to: number) => sizes.slice(from, to).reduce((all, one) => all + one, 0);
  if (sum(0, rows.length) <= LONG) return rows.length ? [{ from: 0, to: rows.length }] : [];
  const kept = rows.map((_, i) => i < HEAD || [...noted].some((at) => Math.abs(at - i) <= NEAR));
  // 表里留着几行的，表头也留着：不然看不出那几个数是什么
  rows.forEach((row, i) => {
    if (!row.top) return;
    for (let at = i + 1; rows[at]?.kind === 'cells' && !rows[at]!.top; at++) if (kept[at]) kept[i] = true;
  });
  const parts: Part[] = [];
  for (let from = 0; from < rows.length; ) {
    let to = from + 1;
    while (to < rows.length && kept[to] === kept[from]) to++;
    const size = sum(from, to), last = parts.at(-1);
    if (!kept[from] && size >= LEAST) {
      const within = last && rows.slice(from - 1, to).every((row, i) => joined(row, rows[from + i]));
      if (within) Object.assign(last, { to, inner: [...(last.inner ?? []), { from, to, size }] });
      else parts.push({ from, to, size });
    }
    // 不值得收的、和前面挨着摆的接成一段
    else if (last && last.size === undefined) last.to = to;
    else parts.push({ from, to });
    from = to;
  }
  return parts;
}
