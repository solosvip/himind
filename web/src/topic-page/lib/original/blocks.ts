// 挨着的几行怎么成块：一段是一块，里面一行一行；一张表、一段代码、一排图各是一整件，拆不开。
import type { Row } from './rows';

/** 一件：一行字，或者整张表、整段代码、一排图（from 到 to，不含 to） */
export interface Chunk {
  from: number;
  to: number;
}

export interface Block {
  quoted: boolean;
  chunks: readonly Chunk[];
}

/** 能和下一行并成一件的 */
function whole({ kind, cells, shots }: Row): string | null {
  if (kind === 'cells' || kind === 'code') return kind;
  return shots.length > 0 && !cells.flat().length ? 'shots' : null;
}

/** 下一行接着这一行，是同一件（同一张表、同一段代码、同一排图） */
export function joined(row: Row, next: Row | undefined): boolean {
  const kind = whole(row);
  return kind !== null && next !== undefined && whole(next) === kind && next.block === row.block && next.quoted === row.quoted && !next.top;
}

export function blocksOf(rows: readonly Row[], { from, to }: Chunk): Block[] {
  const out: { block: number; quoted: boolean; chunks: Chunk[] }[] = [];
  for (let at = from; at < to; ) {
    const { block, quoted } = rows[at]!;
    let end = at + 1;
    while (end < to && joined(rows[end - 1]!, rows[end])) end++;
    const last = out.at(-1);
    if (last?.block === block && last.quoted === quoted) last.chunks.push({ from: at, to: end });
    else out.push({ block, quoted, chunks: [{ from: at, to: end }] });
    at = end;
  }
  return out;
}

/** 后面还有这么多行的一段，理由不等到段末，紧跟着那一行 */
const FAR = 8;

/**
 * 只剩一栏时每处批注的理由排在哪一件后面，照那一件的 from 记：平常排在那一段底下；那一段后面还长的，紧跟着说完的那一行。
 * last 是每处批注在哪一行说完
 */
export function reasonsAfter(blocks: readonly Block[], last: ReadonlyMap<number, number>): Map<number, number[]> {
  const out = new Map<number, number[]>();
  for (const [note, row] of [...last].sort(([a], [b]) => a - b)) {
    const block = blocks.find((one) => one.chunks.some((chunk) => row >= chunk.from && row < chunk.to));
    if (!block) continue;
    const chunk = block.chunks.find((one) => row < one.to)!, end = block.chunks.at(-1)!;
    const at = end.to - chunk.to >= FAR ? chunk.from : end.from;
    out.set(at, [...(out.get(at) ?? []), note]);
  }
  return out;
}

/** 每处批注在哪一行说完（长叶子的那一行） */
export const lastRows = (cuts: readonly (readonly (readonly { ends: readonly number[] }[])[])[]): Map<number, number> =>
  new Map(cuts.flatMap((cells, row) => cells.flatMap((cell) => cell.flatMap((cut) => cut.ends.map((note) => [note, row] as const)))));
