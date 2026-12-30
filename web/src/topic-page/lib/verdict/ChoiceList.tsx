// 开头的几条结论：左边是什么情况，一根细线引到右边选什么（几种情况的，线跟着头一种），下面小字写要付出什么。整条都点得着，点了旁边列它由哪几句得来；
// 窗口窄到一栏时，那几句就摆在点中的那一条下面。
import { Fragment, type ReactNode } from 'react';
import { holding, Leaves, Pieces, type Picking } from '../Say';
import type { Choice, Choices } from './read';

function ChoiceRow({ row, spot, ...picking }: Picking & { row: Choice; spot: string }) {
  const { claims, box, text } = holding(row.claims, spot, picking, true);
  return (
    <li data-row="" {...box}>
      <span className="tp-when">
        {row.when.map((one, i) => (
          <span key={i}>
            <span>
              <Pieces pieces={one} onOpenUrl={picking.onOpenUrl} />
            </span>
            {i === 0 && <i aria-hidden="true" />}
          </span>
        ))}
      </span>
      <span className="tp-take">
        <b>
          <span className="tp-held" {...text}>
            <Pieces pieces={row.pick} onOpenUrl={picking.onOpenUrl} />
          </span>
          {/* 折了行的，叶子跟着最后一个字，不单独掉到下一行 */}
          {'\u2060'}
          <Leaves claims={claims} spot={spot} {...picking} />
        </b>
        <span>
          <Pieces pieces={row.cost} onOpenUrl={picking.onOpenUrl} />
        </span>
      </span>
    </li>
  );
}

interface ChoiceListProps extends Picking, Pick<Choices, 'rows'> {
  at: string;
  /** 点中的那一条下面摆什么；依据摆在旁边时是 null */
  under: ReactNode;
}

export function ChoiceList({ rows, at, under, ...picking }: ChoiceListProps) {
  const picked = Math.max(0, rows.findIndex((_, i) => picking.pickedAt === `${at}.${i}`));
  return (
    <ul className="tp-choices">
      {rows.map((row, i) => (
        <Fragment key={i}>
          <ChoiceRow row={row} spot={`${at}.${i}`} {...picking} />
          {under && i === picked && <li className="tp-under">{under}</li>}
        </Fragment>
      ))}
    </ul>
  );
}
