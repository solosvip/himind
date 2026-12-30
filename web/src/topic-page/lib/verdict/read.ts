// 开头那几条判断怎么读：「结论」是一张三栏的表（情况、选择、代价），「常见误解」是一串「一句话：其实怎样」，那句话有误的记号挂在它后面。
// 都是标准 MD，说明书（SettleGuides.write）教 AI 照着写；认不出这个样子的照普通的块画。
import type { Block, Pairs } from '../blocks';
import type { Piece } from '../prose';

/** 一条结论：什么情况（用逗号隔开的几种，一种一行），选什么，要付出什么 */
export interface Choice {
  when: readonly (readonly Piece[])[];
  pick: readonly Piece[];
  cost: readonly Piece[];
  claims: readonly string[];
}

export interface Choices {
  kind: 'choices';
  rows: readonly Choice[];
}

/** 左边是流传的那句话，右边是其实怎样 */
export interface Myths {
  kind: 'myths';
  rows: Pairs['rows'];
}

/** 流传的一句话最多几个字，才排得进左边那一栏 */
export const LONGEST_MYTH = 24;

/** 一格字从逗号断开，逗号不写 */
const split = (cell: readonly Piece[]) =>
  cell.length === 1 && cell[0]!.style === 'text' ? cell[0]!.text.split(/[，,]\s*/).filter(Boolean).map((text): Piece[] => [{ style: 'text', text }]) : [cell];

/** 「结论」那张表排成一条一条的；栏数不对的还是一张表 */
export const asChoices = (block: Block): Block =>
  block.kind === 'table' && block.columns.length === 3
    ? { kind: 'choices', rows: block.rows.map(({ cells, claims }) => ({ when: split(cells[0]!), pick: cells[1]!, cost: cells[2]!, claims })) }
    : block;

export const asMyths = (block: Block): Block => (block.kind === 'pairs' ? { ...block, kind: 'myths' } : block);
