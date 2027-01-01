// 正文里的表（哪一栏是什么在 tables.ts）：一行一句，点哪行选哪行；没单独写出处的那几行，点了选表头那一句。
// 要比大小的那一栏在每行底下画一根横条；只有名字、一个数、一句短话的排成榜，横条跟在数后面、话跟在横条后面。
import type { CSSProperties } from 'react';
import { textWidth } from '../../tweet';
import type { Piece } from './prose';
import { holding, Leaves, Pieces, type Picking } from './Say';
import type { Column, Row, Table } from './tables';

/** 名字比这长（几个汉字宽）的让它折行，不然别的几栏没地方放 */
const LONG_NAME = 11;

const lengthOf = (pieces: readonly Piece[]) => textWidth(pieces.map((one) => one.text).join(''));

/** 几栏各占多宽：名字不折行，数有多宽占多宽，话占剩下的 */
function tracks(columns: readonly Column[], long: boolean): string {
  // 有一段话的，名字那一栏少占一点：话折行折得晚
  const share = columns.some((one) => one.kind === 'text') ? '.4fr' : '1fr';
  // 长名字折行，也至少留一行写得下八九个字的宽：不然几栏一挤，名字一行只剩两三个字
  const width = { name: `minmax(${long ? 'min(9em, 30%)' : 'max-content'}, ${share})`, number: 'minmax(0, max-content)', text: 'minmax(0, 1fr)' };
  return columns.map((one) => width[one.kind]).join(' ');
}

type Held = ReturnType<typeof holding>;

function TableRow({ table, row, at, whole, ...picking }: Picking & { table: Table; row: Row; at: string; whole: Held }) {
  const own = holding(row.claims, at, picking);
  const box = own.box ?? (whole.box && { ...whole.box, 'data-on': undefined, 'data-fresh': undefined });
  const words = (i: number) => <Pieces pieces={row.cells[i]!} onOpenUrl={picking.onOpenUrl} />;
  const cell = (i: number) => {
    const { kind, name, end, quiet } = table.columns[i]!;
    return (
      <span
        key={i}
        role="cell"
        data-kind={kind}
        data-end={end || undefined}
        data-quiet={quiet || undefined}
        data-bar={i === table.bar || undefined}
        data-name={name}
      >
        {words(i)}
      </span>
    );
  };
  const others = table.columns.map((_, i) => i).filter((i) => i > 0);
  return (
    <div className="tp-tr" role="row" data-row="" data-best={row.best || undefined} {...box}>
      <span role="cell" data-kind="name">
        <span className="tp-held" {...own.text}>
          {words(0)}
        </span>
        <Leaves claims={own.claims} spot={at} {...picking} />
      </span>
      {table.rank === null ? (
        <>
          {others.map(cell)}
          {table.bar !== null && (
            <span className="tp-meter" aria-hidden="true">
              {row.part !== null && <i style={{ width: `${row.part * 100}%` }} />}
            </span>
          )}
        </>
      ) : (
        <>
          {cell(table.bar!)}
          <span className="tp-track" role="cell">
            <i style={{ '--part': row.part ?? 0 } as CSSProperties} />
            {table.rank > 0 && row.cells[table.rank]!.length > 0 && <small>{words(table.rank)}</small>}
          </span>
        </>
      )}
    </div>
  );
}

export function TableBlock({ table, at, ...picking }: Picking & { table: Table; at: string }) {
  const { columns, rows, bar, rank } = table;
  const whole = holding(table.claims, `${at}.all`, picking);
  const long = rows.some((row) => lengthOf(row.cells[0]!) > LONG_NAME);
  const short = columns.filter((one) => one.kind !== 'text');
  const looks = {
    '--cols': tracks(columns, long),
    '--cols-slim': tracks(short, long),
    // 榜上横条最长到哪：给最长的那句话让出地方，不截断
    '--note': rank !== null && rank > 0 ? Math.max(...rows.map((row) => lengthOf(row.cells[rank]!))) : 0,
  } as CSSProperties;
  const heads = rank === null ? columns.map((_, i) => i).filter((i) => i > 0) : [bar!];
  return (
    <div
      className="tp-table"
      role="table"
      data-rank={rank === null ? undefined : ''}
      data-long={long || undefined}
      data-texts={columns.length - short.length > 1 || undefined}
      style={looks}
    >
      <div className="tp-tr tp-th" role="row" data-row="" {...whole.box}>
        <span role="columnheader" data-kind="name">
          <span className="tp-held" {...whole.text}>
            {columns[0]!.name}
          </span>
          <Leaves claims={whole.claims} spot={`${at}.all`} {...picking} />
        </span>
        {heads.map((i) => (
          <span key={i} role="columnheader" data-kind={columns[i]!.kind} data-end={columns[i]!.end || undefined}>
            {columns[i]!.name}
          </span>
        ))}
      </div>
      {rows.map((row, k) => (
        <TableRow key={k} table={table} row={row} at={`${at}.${k}`} whole={whole} {...picking} />
      ))}
    </div>
  );
}
