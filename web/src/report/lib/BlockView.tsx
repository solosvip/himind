// 正文里的一块：小标题、一段话、一步步的几点、表格、并排的图。没变的不重画（正在写的每半秒来一份）。
import { memo, type CSSProperties, type ReactNode } from 'react';
import type { ReportBlock, ReportFigure, ReportSource } from '../../bridge';
import { bareText, citedBits, type Bit } from '../../shared';
import { Figures } from './Figures';
import { glued, titleOf } from './readReport';

export interface BlockViewProps {
  block: ReportBlock;
  sources: readonly ReportSource[];
  numberOf(key: string): number | null;
  /** 开头先答的那一段 */
  lead: boolean;
  /** 正在写：出处还没核对 */
  writing: boolean;
  /** 前面几块里一共几处出处 */
  from: number;
  /** 正看着的那一处，在这一块里的话 */
  on: number | null;
  /** 点了正文里的第几处 */
  onCite(at: number): void;
  onOpen(source: ReportSource): void;
}

/** 出处的名字念多长 */
const SPOKEN = 40;
/** 表格里没有内容的格子 */
const NOTHING = /^(?:没写到|没有写|无|[-—–]*)$/;
/** 表格最左边那一列平常放得下多宽的字（汉字算 2） */
const LABEL = 10;
const widthOf = (text: string) => [...text].reduce((sum, one) => sum + (one > '\u2e80' ? 2 : 1), 0);

export const BlockView = memo(function BlockView({ block, sources, numberOf, lead, writing, from, on, onCite, onOpen }: BlockViewProps) {
  let next = from;
  const cite = ({ n, quote }: Extract<Bit, { kind: 'cite' }>) => {
    const at = next++, source = sources[n - 1]!;
    if (writing) return <i key={`c${at}`} className="rp-dot" aria-hidden="true" />;
    const name = `出处 ${n}，${source.gone ? '原内容已删除' : (quote ?? titleOf(source)).slice(0, SPOKEN)}`;
    return (
      <button key={`c${at}`} type="button" className="rp-cite part-focus" data-cite={at} aria-label={name} aria-pressed={at === on}
        aria-disabled={source.gone || undefined} onClick={() => onCite(at)}>
        {n}
      </button>
    );
  };
  const one = (bit: Bit, at: number): ReactNode => (bit.kind === 'cite' ? cite(bit) : bit.strong ? <b key={at}>{bit.text}</b> : bit.text);
  const words = (text: string) =>
    glued(citedBits(text, numberOf)).map((bit, at) => (bit.kind === 'glue' ? <span key={at} className="rp-glue">{bit.bits.map(one)}</span> : one(bit, at)));
  // 图下面的字在这里就写好：第几处出处是一路数下来的
  const figures = (list: readonly ReportFigure[]) =>
    list.length > 0 && <Figures {...{ figures: list, sources, onOpen }} says={list.map((one) => one.text && words(one.text))} />;

  switch (block.kind) {
    case 'heading': return <h2>{words(block.text)}</h2>;
    case 'text': return <p className={lead ? 'rp-lead' : undefined}>{words(block.text)}</p>;
    case 'figures': return figures(block.figures);
    case 'list': {
      const List = block.ordered ? 'ol' : 'ul';
      return (
        <List className="rp-list">
          {block.items.map((item, at) => (
            <li key={at} data-passage={writing ? undefined : ''} data-changing={item.changing} aria-busy={item.changing}>
              {words(item.text)}{figures(item.figures)}
            </li>
          ))}
        </List>
      );
    }
    case 'table': {
      const [corner, ...names] = block.head;
      return (
        <div className="rp-wide">
          <table className="rp-table" data-long={block.rows.some(([label = '']) => widthOf(bareText(label)) > LABEL) || undefined}
            style={{ '--rp-cols': block.head.length } as CSSProperties}>
            <thead><tr><th scope="col">{words(corner ?? '')}</th>{names.map((name, at) => <th key={at} scope="col">{words(name)}</th>)}</tr></thead>
            <tbody>
              {block.rows.map(([label, ...cells], at) => (
                <tr key={at}>
                  <th scope="row">{words(label ?? '')}</th>
                  {cells.map((cell, n) => <td key={n} data-none={NOTHING.test(cell.trim()) || undefined}>{words(cell)}</td>)}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      );
    }
  }
});
