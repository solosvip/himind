// 改一段时框里的几行：清单、步骤一条一行，表和「名字：说明」左右分栏，加黑的半句单独一格。每格的高度跟着字长。
import type { CSSProperties } from 'react';
import { Button, RowButton } from '../../../parts';
import { isFolded, isSplit, runsOf, type Row } from './sheet';

export interface SheetActs {
  type(id: number, col: number, text: string, when: number): void;
  remove(id: number): void;
  /** 在这一行后面添一行 */
  add(id: number): void;
}

/** 不到这么多个字宽的一栏，有多宽占多宽；别的照字数分剩下的。都短的，第一栏以外最宽的那栏占剩下的 */
const SHORT = 8;

export function tracks(wide: readonly number[]): string {
  const widest = wide.length > 1 ? wide.lastIndexOf(Math.max(...wide.slice(1))) : 0;
  return wide.map((w, i) => (w <= SHORT && i !== widest ? `${Math.max(w, 2) + 1.5}em` : `minmax(0, ${Math.min(Math.max(w, 6), 16)}fr)`)).join(' ');
}

const HINTS: Record<Row['form'], readonly string[]> = {
  plain: ['内容'], title: ['小标题'], lead: ['重点', '说明'], pair: ['名称', '说明'], cells: ['重点', '说明', '补充'], row: [],
};
const UNITS: Partial<Record<Row['look'], string>> = { list: '条', steps: '步', table: '行' };
/** 每一格空着时写什么：表里写是哪一栏 */
function hintsOf(row: Row, head: Row | null): readonly string[] {
  if (row.look === 'head') return ['栏名'];
  if (row.form !== 'row') return HINTS[row.form];
  return row.cells.map((_, i) => head?.cells[i]?.replace(/〔\d+〕/g, '').trim() || '内容');
}

interface CellProps {
  row: Row;
  col: number;
  hint: string;
  acts: SheetActs;
  /** 按 Tab 不停在这一格：折着排的表，每行前面都写着一遍的栏名 */
  skip?: boolean;
  style?: CSSProperties;
}

function Cell({ row, col, hint, acts, skip, style }: CellProps) {
  const text = row.cells[col]!;
  return (
    <span className="tp-sh-cell" data-text={text} data-empty={!text || undefined} style={style}>
      <textarea
        rows={1}
        data-cell={`${row.id}.${col}`}
        aria-label={hint}
        placeholder={hint}
        tabIndex={skip ? -1 : undefined}
        value={text}
        onChange={(event) => acts.type(row.id, col, event.target.value, event.timeStamp)}
      />
    </span>
  );
}

interface RunProps {
  run: readonly Row[];
  /** 每一行是第几步（不是步骤的不写） */
  steps: ReadonlyMap<number, number>;
  /** 只剩这一行，没什么好删的 */
  only: boolean;
  acts: SheetActs;
}

function Run({ run, steps, only, acts }: RunProps) {
  const first = run[0]!, look = first.look === 'head' ? 'table' : first.look, head = first.look === 'head' ? first : null;
  const folded = isFolded(first);
  const wide = run.find((row) => row.wide && isSplit(row.form))?.wide ?? [1];
  // 清单里有一整句的，前面点一个点；全是分了栏的不点
  const dots = look === 'list' && run.some((row) => !isSplit(row.form)), marked = dots || look === 'steps';
  const style = folded ? undefined : ({ '--cols': `${marked ? 'max-content ' : ''}${tracks(wide)}` } as CSSProperties);
  const start = marked ? 2 : 1, unit = UNITS[look];
  const line = (row: Row) => {
    const hints = hintsOf(row, head);
    const cells = row.cells.map((_, i) => {
      // 比别的行少几格的，最后一格占满剩下的
      const span = !folded && i === row.cells.length - 1 && row.form !== 'lead' ? { gridColumn: `${start + i} / -2` } : undefined;
      const cell = <Cell key={i} {...{ row, acts }} col={i} hint={hints[Math.min(i, hints.length - 1)]!} style={span} />;
      if (!folded) return cell;
      return (
        <div key={i} className="tp-sh-named">
          {head && i < head.cells.length ? <Cell row={head} col={i} hint="栏名" acts={acts} skip /> : <span />}
          {cell}
        </div>
      );
    });
    return (
      <div key={row.id} className="tp-sh-row" data-form={row.form} data-head={row.look === 'head' || undefined} data-best={row.bold?.[0] || undefined}>
        {marked && <span className="tp-sh-mark">{look === 'steps' ? `${steps.get(row.id)}.` : isSplit(row.form) ? '' : '•'}</span>}
        {row.form === 'lead' || folded ? <div className="tp-sh-stack" style={folded ? undefined : { gridColumn: `${start} / -2` }}>{cells}</div> : cells}
        {row.look !== 'head' && !only && (
          <RowButton className="tp-sh-drop" icon="close" size="sm" label={`删除这一${unit ?? '行'}`} onClick={() => acts.remove(row.id)} />
        )}
      </div>
    );
  };
  return (
    <div className="tp-sh-run" data-look={look} data-folded={folded || undefined} style={style}>
      {(folded ? run.slice(head ? 1 : 0) : run).map(line)}
      {unit && (
        <Button className="tp-sh-add" size="sm" variant="plain" icon="plus" onClick={() => acts.add(run.at(-1)!.id)}>
          添加一{unit}
        </Button>
      )}
    </div>
  );
}

export function SheetRows({ rows, numbers, acts }: { rows: readonly Row[]; numbers: readonly number[]; acts: SheetActs }) {
  const steps = new Map(rows.map((row, i) => [row.id, numbers[i]!]));
  return runsOf(rows).map((run) => <Run key={run[0]!.id} {...{ run, steps, acts }} only={rows.length === 1} />);
}
