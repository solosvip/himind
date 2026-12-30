// 格子里的回车、退格、删行、粘贴。防：回车把一句话打丢了、删一步号不跟着变、粘一张表进来散成一堆字、光标跳到别处。
import { describe, expect, it } from 'vitest';
import { addAfter, back, enter, neighbour, paste, remove, typeIn, type Edited } from './edit';
import { did, openSheet, redone, typed, undone } from './history';
import { readSheet, writeSheet, type Row } from './sheet';

const TABLE = '| 型号 | 重量 |\n| --- | --- |\n| 小号 | 120 克 |\n| 中号 | 180 克 |';
/** 光标停在「哪一行哪一格第几个字前面」，和写回去的字 */
const result = ({ rows, caret }: Edited) => {
  const i = rows.findIndex((row) => row.id === caret.id), cell = rows[i]!.cells[caret.col]!;
  return { text: writeSheet(rows), at: `${i}.${caret.col} ${cell.slice(0, caret.at)}▏${cell.slice(caret.at)}` };
};
const spot = (rows: readonly Row[], i: number, col = 0, at = 0) => ({ id: rows[i]!.id, col, at });

describe('回车', () => {
  it('一整句从光标断成两行，步骤后面的号跟着变', () => {
    const rows = readSheet('1. 倒水等着\n2. 再倒');
    expect(result(enter(rows, spot(rows, 0, 0, 2)))).toEqual({ text: '1. 倒水\n2. 等着\n3. 再倒', at: '1.0 ▏等着' });
  });
  it('正文断成两段，中间空一行', () => {
    const rows = readSheet('**先磨细。** 流得太快。再尝一杯。');
    expect(result(enter(rows, spot(rows, 0, 0, 2))).at).toBe('0.1 ▏流得太快。再尝一杯。');
    expect(result(enter(rows, spot(rows, 0, 1, 5)))).toEqual({ text: '**先磨细。** 流得太快。\n\n再尝一杯。', at: '1.0 ▏再尝一杯。' });
  });
  it('表里去下一格，最后一格再按就添一行；空着的一项再按一下，出了清单接着写正文', () => {
    const rows = readSheet(TABLE), next = enter(rows, spot(rows, 1, 0, 1));
    expect(next.rows).toBe(rows);
    const added = enter(rows, spot(rows, 1, 1, 0));
    expect(result(added)).toEqual({ text: TABLE, at: '2.0 ▏' });
    expect(writeSheet(typeIn(added.rows, added.caret.id, 0, '大号'))).toBe(TABLE.replace('| 中号', '| 大号 |  |\n| 中号'));
    const list = readSheet('- 一条'), more = addAfter(list, list[0]!.id), out = enter(more.rows, more.caret);
    expect(writeSheet(typeIn(out.rows, out.caret.id, 0, '接着说'))).toBe('- 一条\n\n接着说');
  });
});

describe('行首退格', () => {
  it('接回上一行，光标停在接上的地方；空着的一行整个删掉', () => {
    const rows = readSheet('- 一条\n- 两条');
    expect(result(back(rows, spot(rows, 1))!)).toEqual({ text: '- 一条两条', at: '0.0 一条▏两条' });
    const more = addAfter(rows, rows[1]!.id);
    expect(result(back(more.rows, more.caret)!)).toEqual({ text: '- 一条\n- 两条', at: '1.0 两条▏' });
  });
  it('分了栏的、上一行是别的样子的，只是退到上一格，字不动', () => {
    const rows = readSheet(`先看这张。\n\n${TABLE}\n\n说明`);
    for (const [i, at] of [[2, '1.1 重量▏'], [4, '3.1 180 克▏']] as const) expect(result(back(rows, spot(rows, i))!)).toEqual({ text: writeSheet(rows), at });
    expect(back(rows, spot(rows, 0))).toBeNull();
  });
});

describe('删一行', () => {
  it('光标到下一行；表里删光了表头跟着走；都删光了留一行空的', () => {
    const rows = readSheet(`${TABLE}\n\n说明`);
    let now = remove(rows, rows[1]!.id);
    expect(result(now)).toEqual({ text: '| 型号 | 重量 |\n| --- | --- |\n| 中号 | 180 克 |\n\n说明', at: '1.0 ▏中号' });
    now = remove(now.rows, now.rows[1]!.id);
    expect(result(now)).toEqual({ text: '说明', at: '0.0 ▏说明' });
    expect(result(remove(now.rows, now.rows[0]!.id))).toEqual({ text: '', at: '0.0 ▏' });
  });
  it('删掉中间一段，前后两段照旧分开', () => {
    const rows = readSheet('一段\n\n- 一条\n接着写的');
    expect(writeSheet(remove(rows, rows[1]!.id).rows)).toBe('一段\n\n接着写的');
  });
});

describe('粘贴好几行', () => {
  it('粘进一条清单：一行一条，自己带的点和号去掉，光标后面的字跟在最后', () => {
    const rows = readSheet('- 一条后面');
    expect(result(paste(rows, spot(rows, 0, 0, 2), 2, '甲\n- 乙\n\n2、 丙')!)).toEqual({ text: '- 一条甲\n- 乙\n- 丙后面', at: '2.0 丙▏后面' });
  });
  it('粘进正文：一行一段，清单和表认出来', () => {
    const rows = readSheet('开头');
    expect(result(paste(rows, spot(rows, 0, 0, 2), 2, `。\n第二行\n- 一条\n- 两条\n${TABLE}`)!).text).toBe(`开头。\n\n第二行\n\n- 一条\n- 两条\n\n${TABLE}`);
  });
  it('粘进表里一格：接成一行，不多出一栏；只有一行的照平常那样粘', () => {
    const rows = readSheet(TABLE);
    expect(result(paste(rows, spot(rows, 1, 0, 2), 2, '（白\n色）')!)).toMatchObject({ at: '1.0 小号（白 色）▏' });
    expect(paste(rows, spot(rows, 1), 0, '一行\n')).toBeNull();
  });
});

it('方向键：表里上下走停在同一栏，走到头了没有下一格', () => {
  const rows = readSheet(`${TABLE}\n\n说明`);
  expect(neighbour(rows, spot(rows, 1, 1), 1, true)).toMatchObject({ id: rows[2]!.id, col: 1 });
  expect(neighbour(rows, spot(rows, 2, 1), 1, true)).toMatchObject({ id: rows[3]!.id, col: 0 });
  expect(neighbour(rows, spot(rows, 3), 1)).toBeNull();
});

it('添一段：一个字都没有时，给一行空的写', () => {
  const { rows } = openSheet('');
  expect([rows.map((row) => row.cells), writeSheet(typeIn(rows, rows[0]!.id, 0, '多闷十秒。'))]).toEqual([[['']], '多闷十秒。']);
});

it('撤销：连着打的字一步退掉，停一会儿再打的算另一步；回车断开的也退得回去、放得回来', () => {
  let sheet = openSheet('- 一条');
  const { id } = sheet.rows[0]!, text = () => writeSheet(sheet.rows);
  sheet = typed(sheet, id, 0, '一条甲', 100);
  sheet = typed(sheet, id, 0, '一条甲乙', 300);
  sheet = typed(sheet, id, 0, '一条甲乙丙', 5000);
  sheet = did(sheet, { id, col: 0, at: 2 }, enter(sheet.rows, { id, col: 0, at: 2 }));
  expect(text()).toBe('- 一条\n- 甲乙丙');
  const steps = [text()];
  for (let i = 0; i < 3; i++) {
    sheet = undone(sheet);
    steps.push(text());
  }
  expect(steps).toEqual(['- 一条\n- 甲乙丙', '- 一条甲乙丙', '- 一条甲乙', '- 一条']);
  expect(sheet.caret).toEqual({ id, col: 0, at: 2 });
  expect(undone(sheet)).toBe(sheet);
  expect(writeSheet(redone(redone(redone(sheet))).rows)).toBe('- 一条\n- 甲乙丙');
});
