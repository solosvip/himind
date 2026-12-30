// 一步步看时，一段里还没来的字先拿掉：一句话等它挂着的几句说法都来了才出现，没挂说法的字等这一块挂着的都到齐。
// 一处都没挂的一整块（「照着这个格式记：」）跟着后面那块来，后面没有就跟着前面那块；只有加黑的一句的，讲的是整段，整段到齐才出来。用户自己写的、没挂说法的一直在。
import { textWidth } from '../../../tweet';
import { cited, isBrief, type Block, type Cell, type Clash, type Plain } from '../blocks';
import type { Line, Piece, Run } from '../prose';

export interface Come {
  /** 这一句来了没有；页上没有这一句（挪走了、拿掉了）是 undefined，当作没挂 */
  here(claim: string): boolean | undefined;
  /** 到这时有两个人说了、或者有人说相反的那几句：争议那一件才立得起来 */
  argued: ReadonlySet<string>;
  /** 这一步以后才有的名字：后面几条的作者、查证翻过的网站 */
  later: readonly string[];
}

/** 几方还没到齐时，标签先写这个：后来的结论这时还没有 */
const OPEN = '没有定论';
/** 两个字以下的名字到处都碰得上，不拿它认是哪一方 */
const SHORTEST = 2;

const bare = (text: string) => text.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
const plain = (pieces: readonly Piece[]) => pieces.map((one) => one.text).join('');

/** 后半句还没来：停在逗号上的换成句号 */
function closed(run: Run): Run {
  const all = [...run.body, ...run.tail], text = plain(all);
  if (/[。！？!?….」』”）)]$/.test(text)) return run;
  const stop = /\p{Script=Han}/u.test(text) ? '。' : '.', end = all.at(-1);
  if (!end) return run;
  if (end.style !== 'text') return { ...run, tail: [...run.tail, { style: 'text', text: stop }] };
  const done = { ...end, text: end.text.replace(/[，、；：,;:\s]+$/, '') + stop };
  return run.tail.length ? { ...run, tail: [...run.tail.slice(0, -1), done] } : { ...run, body: [...run.body.slice(0, -1), done] };
}

export function pruner({ here, argued, later }: Come): (blocks: Block[], by: 'ai' | 'user') => Block[] {
  const held = (ids: readonly string[]) => ids.filter((id) => here(id) !== undefined);
  const all = (ids: readonly string[]) => ids.every((id) => here(id) !== false);
  /** 自己挂着说法的照自己的，没挂的照 rest */
  const come = (ids: readonly string[], rest: boolean) => (held(ids).length ? all(ids) : rest);

  const lineOf = (line: Line, rest: boolean): Line => {
    const left = line.filter((run) => come(run.claims ?? [], rest));
    return left.length && left.at(-1) !== line.at(-1) ? [...left.slice(0, -1), closed(left.at(-1)!)] : left;
  };
  const idsOf = (line: Line) => line.flatMap((run) => run.claims ?? []);
  /** 清单里的一条：没挂说法的字等这一条挂着的，一处都没挂的等整块 */
  const itemOf = (line: Line, rest: boolean) => lineOf(line, come(idsOf(line), rest));
  const isLater = (cell: Cell) => cell.says.some((say) => {
    const said = bare(plain(say));
    return later.some((name) => textWidth(bare(name)) >= SHORTEST && said.includes(bare(name)));
  });

  const clash = (block: Clash, full: boolean): Clash | null => {
    const title = held(block.claims);
    if (!all(title) || (title.length > 0 && !title.some((id) => argued.has(id)))) return null;
    const sides = block.sides.filter((side) => all(side.claims) && !isLater(side));
    if (sides.length < 2) return null;
    if (sides.length < block.sides.length) return { ...block, sides, tag: OPEN, reads: [] };
    return { ...block, reads: block.reads.map((line) => itemOf(line, full)).filter((line) => line.length > 0) };
  };
  const paragraph = (block: Plain, full: boolean): Plain | null => {
    const lead = lineOf(block.lead, full), lines = block.lines.map((line) => lineOf(line, full));
    return lead.length || lines.some((line) => line.length) ? { ...block, lead, lines } : null;
  };

  const cut = (block: Block): Block | null => {
    const full = all(cited(block));
    switch (block.kind) {
      case 'grid': {
        const cells = block.cells.filter((cell) => come(cell.claims, full));
        return cells.length ? { ...block, cells } : null;
      }
      case 'pairs': {
        // 一条误解：说错的那句还没存进来，先不讲它错在哪
        const rows = block.rows.filter((row) => all(row.wrong)).map((row) => ({ ...row, line: itemOf(row.line, come(row.wrong, full)) }))
          .filter((row) => row.line.length > 0);
        return rows.length ? { ...block, rows } : null;
      }
      case 'table': {
        // 自己没写出处的那几行，出处写在表头里
        const rows = block.rows.filter((row) => come(row.claims, come(block.claims, full)));
        return rows.length ? { ...block, rows } : null;
      }
      case 'list':
      case 'steps': {
        const lines = block.lines.map((line) => itemOf(line, full)).filter((line) => line.length > 0);
        return lines.length ? { ...block, lines } : null;
      }
      case 'clash':
        return clash(block, full);
      case 'p':
        return paragraph(block, full);
      default:
        // 引用、能复制的一段：缺一截就没法照着用，整块到齐才出来
        return full ? block : null;
    }
  };

  return (blocks, by) => {
    // undefined 是一处都没挂
    const left = blocks.map((block) => (held(cited(block)).length ? cut(block) : undefined));
    if (left.every((one) => one === undefined)) return by === 'user' ? blocks : [];
    const whole = all(blocks.flatMap(cited));
    const after = (i: number) => left.slice(i + 1).find((one) => one !== undefined);
    const before = (i: number) => left.slice(0, i).findLast((one) => one !== undefined);
    return blocks.flatMap((block, i) => {
      const own = left[i];
      if (own !== undefined) return own ?? [];
      if (isBrief(block)) return whole ? [block] : [];
      const beside = block.kind === 'note' ? before(i) : (after(i) === undefined ? before(i) : after(i));
      return beside ? [block] : [];
    });
  };
}
