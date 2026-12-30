// 正文里的一块怎么画：段落、清单、步骤、引用，和几格、两栏清单、有争议的一件、能复制的一段（怎么认在 blocks.ts）；表在 TableBlock.tsx。
// 一格、一件争议整块都点得着，底色只垫在写着名字的那几个字上。
import { useRef, type ReactNode } from 'react';
import { Button } from '../../parts';
import type { Block, Cell, Clash, Pairs } from './blocks';
import { heldBy } from './plan';
import type { Line } from './prose';
import { By, claimsOf, holding, Leaves, Pieces, SayLine, type Picking } from './Say';
import { RowList } from './rows/RowList';
import { TableBlock } from './TableBlock';
import { useCols } from './useCols';
import { ChoiceList } from './verdict/ChoiceList';
import { MythList } from './verdict/MythList';

/** at 是这一块在页上的哪一处 */
type Drawn = Picking & { at: string };

interface ChunkProps extends Drawn {
  block: Block;
  /** 依据摆在这一块下面；不摆是 null */
  proof: ReactNode;
  onCopy(text: string): void;
}

/** 一行最多摆几格：四格以内排一行，再多三个一行 */
const colsOf = (many: number) => (many <= 4 ? many : 3);

function CellBox({ cell, at, ...picking }: Drawn & { cell: Cell }) {
  const { claims, box, text } = holding(cell.claims, at, picking);
  return (
    <div className="tp-cell" {...box}>
      <b>
        <span className="tp-held" {...text}>
          {cell.big}
        </span>
        {/* 折了行的，叶子跟着最后一个字，不单独掉到下一行 */}
        {'\u2060'}
        <Leaves claims={claims} spot={at} {...picking} />
      </b>
      {cell.says.map((say, i) => (
        <span key={i} data-more={i > 0 || undefined}>
          <Pieces pieces={say} onOpenUrl={picking.onOpenUrl} />
        </span>
      ))}
    </div>
  );
}

function Cells({ cells, className, at, ...picking }: Drawn & { cells: readonly Cell[]; className: string }) {
  const row = useRef<HTMLDivElement>(null);
  const words = cells.map((cell) => [cell.big, cell.says, claimsOf(cell.claims, picking.byId).map(heldBy)]);
  useCols(row, colsOf(cells.length), JSON.stringify(words));
  return (
    <div className={className} ref={row} data-row="">
      {cells.map((cell, i) => (
        <CellBox key={i} cell={cell} at={`${at}.${i}`} {...picking} />
      ))}
    </div>
  );
}

function PairList({ rows, at, ...picking }: Drawn & Pick<Pairs, 'rows'>) {
  return (
    <ul className="tp-pairs">
      {rows.map((row, i) => (
        // 挨着几行讲的是同一样东西，名字只写一次
        <li key={i} data-more={row.name === rows[i - 1]?.name || undefined}>
          <b>{row.name !== rows[i - 1]?.name && row.name}</b>
          <span>
            <SayLine line={row.line} at={`${at}.${i}`} {...picking} />
            <By at={`${at}.${i}`} by={picking.by} />
          </span>
        </li>
      ))}
    </ul>
  );
}

/** 还没分出对错的那种用红字 */
const OPEN = '没有定论';

function ClashBox({ clash, at, ...picking }: Drawn & { clash: Clash }) {
  const { claims, box, text } = holding(clash.claims, at, picking);
  return (
    <div className="tp-clash" {...box}>
      <header data-row="">
        <b>
          <span className="tp-held" {...text}>
            {clash.title}
          </span>
          <Leaves claims={claims} spot={at} {...picking} />
        </b>
        <em data-open={clash.tag === OPEN || undefined}>{clash.tag}</em>
      </header>
      <Cells className="tp-sides" cells={clash.sides} at={`${at}.side`} {...picking} />
      {clash.reads.map((line, i) => (
        <p key={i}>
          <SayLine line={line} at={`${at}.${i}`} {...picking} />
        </p>
      ))}
    </div>
  );
}

/** 命令里带连字符的一截（开关、文件名）整个换行：「-fa」断成「-」和「fa」，就看不出是哪个开关。太长的照常断 */
const LONGEST_PART = 40;
const isPart = (word: string) => word.length <= LONGEST_PART && /^(?=.*-)[!-~]+$/.test(word);

function CodeBox({ code, lines, at, onCopy, ...picking }: Drawn & { code: string; lines: readonly Line[]; onCopy(text: string): void }) {
  const claims = claimsOf(lines.flatMap((line) => line.flatMap((run) => run.claims ?? [])), picking.byId);
  return (
    <div className="tp-code">
      {/* 浮着的写在前面，头一行的字才让得开它 */}
      <span data-row="">
        <Leaves claims={claims} spot={at} bare {...picking} />
        <Button size="sm" icon="copy" onClick={() => onCopy(code)}>
          复制
        </Button>
      </span>
      <pre>{code.split(/(\s+)/).map((word, i) => (isPart(word) ? <span key={i}>{word}</span> : word))}</pre>
    </div>
  );
}

export function Chunk({ proof, ...rest }: ChunkProps) {
  const { block, at, onCopy, ...picking } = rest;
  // 几条结论隔得开，一行一件事的一节可以很长：依据跟着点中的那一条
  if (block.kind === 'choices') return <ChoiceList rows={block.rows} at={at} under={proof} {...picking} />;
  if (block.kind === 'rows') return <RowList rows={block.rows} at={at} under={proof} {...picking} />;
  return (
    <>
      <Shape {...rest} />
      {(block.kind === 'table' || block.kind === 'code') && <By at={at} by={picking.by} />}
      {proof}
    </>
  );
}

function Shape({ block, at, onCopy, ...picking }: Omit<ChunkProps, 'proof'>) {
  const say = (line: Line, i: number | string) => (
    <>
      <SayLine line={line} at={`${at}.${i}`} {...picking} />
      <By at={`${at}.${i}`} by={picking.by} />
    </>
  );
  const items = (lines: readonly Line[]) => lines.map((line, i) => <li key={i}>{say(line, i)}</li>);
  switch (block.kind) {
    case 'table':
      return <TableBlock table={block} at={at} {...picking} />;
    case 'grid':
      return <Cells className="tp-cells" cells={block.cells} at={at} {...picking} />;
    case 'pairs':
      return <PairList rows={block.rows} at={at} {...picking} />;
    case 'choices':
    case 'rows':
      return null;
    case 'myths':
      return <MythList rows={block.rows} at={at} {...picking} />;
    case 'clash':
      return <ClashBox clash={block} at={at} {...picking} />;
    case 'code':
      return <CodeBox code={block.code ?? ''} lines={block.lines} at={at} onCopy={onCopy} {...picking} />;
    case 'list':
      return <ul>{items(block.lines)}</ul>;
    case 'steps':
      return <ol start={block.start}>{items(block.lines)}</ol>;
    case 'quote':
      return (
        <blockquote>
          {block.lines.map((line, i) => (
            <p key={i}>{line.length ? say(line, i) : ' '}</p>
          ))}
        </blockquote>
      );
    case 'note':
      return <p className="tp-note">{say(block.lines[0]!, 0)}</p>;
    case 'p':
      return (
        <p>
          {block.lead.length > 0 && <b className="tp-lead">{say(block.lead, 'lead')}</b>}
          {say(block.lines[0]!, 0)}
        </p>
      );
  }
}
