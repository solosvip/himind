// 结论、误解、几格、两栏、表、有争议的一件：后台写之前先认一遍，写坏了的退回去。两边认的得是同一套（防：后台说写对了，页上却散成一堆字）。
import { expect, test } from 'vitest';
import sample from '../../../../app/Tests/Samples/knowledge/page-forms.json';
import { readBlocks, type Block, type Cell } from './blocks';
import { citedIn, type Piece } from './prose';
import { asChoices, asMyths } from './verdict/read';

const cellsIn = (block: Block): readonly Cell[] => (block.kind === 'grid' ? block.cells : block.kind === 'clash' ? block.sides : []);

test.each(sample.cases.map((one) => [one.name, one] as const))('%s', (_name, one) => {
  const blocks = readBlocks(one.text.join('\n'));
  expect(blocks.flatMap(cellsIn).map(({ big, says, claims }) => ({ big, says: says.length, cited: claims }))).toEqual(one.cells);
  expect(blocks.flatMap((block) => (block.kind === 'pairs' ? block.rows.map((row) => row.name) : []))).toEqual(one.pairs);
  const tables = blocks.flatMap((block) => (block.kind === 'table' ? [block] : []));
  expect(tables.map(({ columns, bar, rows, claims }) => ({
    columns: columns.map((column) => column.name), bar, rows: rows.length, cited: [...claims, ...rows.flatMap((row) => row.claims)].sort(),
  }))).toEqual(one.tables);
  const clashes = blocks.flatMap((block) => (block.kind === 'clash' ? [block] : []));
  expect(clashes.map(({ title, tag, claims, sides, reads }) => ({ title, tag, cited: claims, sides: sides.length, reads: reads.length }))).toEqual(one.clashes);
});

const plain = (cell: readonly Piece[]) => cell.map((one) => one.text).join('');

test.each(sample.verdicts.map((one) => [one.name, one] as const))('结论：%s', (_name, one) => {
  const blocks = readBlocks(one.text.join('\n'), 'rows').map(asChoices), only = blocks.length === 1 && blocks[0]!.kind === 'choices' ? blocks[0]!.rows : null;
  const said = only && only.map(({ when, pick, cost, claims }) => ({ when: when.map(plain), pick: plain(pick), cost: plain(cost), cited: claims }));
  expect(said).toEqual(one.rows);
});

test.each(sample.myths.map((one) => [one.name, one] as const))('常见误解：%s', (_name, one) => {
  const blocks = readBlocks(one.text.join('\n'), 'myths').map(asMyths), only = blocks.length === 1 && blocks[0]!.kind === 'myths' ? blocks[0]!.rows : null;
  expect(only && only.map(({ name, wrong, line }) => ({ said: name, cited: [...new Set([...wrong, ...citedIn([line])])] }))).toEqual(one.rows);
});
