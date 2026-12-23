// 设置「统计」（统计页第 01 张）的几样零件：一排大数字、最近 30 天的小柱子、数字靠右的表、作者那一行。
// 数字一律等宽，上下行对得齐；表头和数字都靠右。只画，数怎么算在 statsText.ts。没读到的写「—」。
import type { CSSProperties, ReactNode } from 'react';
import type { IconName } from '../../icons';
import { Icon } from '../../icons';
import { Avatar } from '../../parts';
import { sizeText } from '../../shared';
import { barHeights, dayLabels, numberText, recentText, type Cell } from './statsText';

/** 还没读到、读不到时数字写什么 */
export const NONE = '—';

export function Tiles({ tiles, ...rest }: { tiles: readonly { label: string; value: number | null }[]; 'data-row'?: string }) {
  return (
    <div className="stat-tiles" style={{ '--stat-cols': tiles.length } as CSSProperties} {...rest}>
      {tiles.map((one) => (
        <div key={one.label} className="stat-tile" data-tile={one.label}>
          <div className="set-desc">{one.label}</div>
          <div className="stat-big">{one.value === null ? NONE : numberText(one.value)}</div>
        </div>
      ))}
    </div>
  );
}

/** 最近 30 天：一天一根，高矮照最多的那天；鼠标停上去写哪天几条。note 是还没读到、读不到时右边那句 */
export function DayChart({ days, count, note }: { days: readonly number[] | null; count: number; note?: string }) {
  const labels = dayLabels(count, new Date());
  const heights = days ? barHeights(days) : [];
  return (
    <div className="stat-chart" data-row="最近 30 天">
      <div className="set-store-top">
        <span className="set-label">{`最近 ${count} 天`}</span>
        <span className="set-val">{days ? recentText(days) : note}</span>
      </div>
      <div className="stat-bars" role="img" aria-label={days ? days.map((one, index) => `${labels[index]} ${numberText(one)} 条`).join('，') : (note ?? '')}>
        {days?.map((one, index) => (
          <button key={index} type="button" tabIndex={-1} className="stat-day" data-tip={`${labels[index]}　${numberText(one)} 条`}>
            <i style={{ height: `${heights[index]}%` }} />
          </button>
        ))}
      </div>
      <div className="stat-axis">
        <span>{labels[0]}</span>
        <span>{labels[count - 1]}</span>
      </div>
    </div>
  );
}

/** 表：左边一列名字，右边几列数字；strong 那一列用深字（「全部」） */
export function Table({ head, children }: { head: readonly string[]; children: ReactNode }) {
  return (
    <>
      <div className="set-row stat-row stat-head" aria-hidden="true">
        <span />
        {head.map((one) => (
          <span key={one} className="stat-cell">
            {one}
          </span>
        ))}
      </div>
      {children}
    </>
  );
}

export function TableRow({ icon, name, cells, strong, ...rest }: {
  icon?: IconName;
  name: string;
  cells: readonly Cell[];
  strong: number;
  'data-row'?: string;
}) {
  const text = (cell: Cell) => (cell === null ? NONE : typeof cell === 'number' ? numberText(cell) : sizeText(cell.bytes));
  const none = (cell: Cell) => cell === null || cell === 0 || (typeof cell === 'object' && cell.bytes === 0);
  return (
    <div className="set-row stat-row" {...rest}>
      <span className="set-label stat-name">
        {icon && <Icon name={icon} size="md" />}
        {name}
      </span>
      {cells.map((cell, index) => (
        <span key={index} className="stat-cell" data-strong={index === strong ? '' : undefined} data-none={none(cell) ? '' : undefined}>
          {text(cell)}
        </span>
      ))}
    </div>
  );
}

/** 收藏最多的作者一行：头像、名字、比多少的细条、几条 */
export function AuthorLine({ avatar, name, count, share }: { avatar: string | null; name: string; count: number; share: number }) {
  return (
    <div className="set-row stat-author" data-row={name}>
      <Avatar src={avatar} name={name} size="xs" />
      <span className="set-label">{name}</span>
      <span className="stat-meter" aria-hidden="true">
        <i style={{ width: `${share}%` }} />
      </span>
      <span className="stat-num">{numberText(count)}</span>
    </div>
  );
}
