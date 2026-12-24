// 待归类里的一项：左边是哪几条收藏说的（点了去看那一条），中间线收拢到叶子上，右边是叫什么、为什么没放、能怎么办。
import type { CSSProperties, MouseEvent } from 'react';
import type { SourceItem, WaitingCell, WaitingTrunk } from '../../bridge';
import { reachable, Source } from '../../library';
import { Button, tokenPx } from '../../parts';
import { Converge } from './Converge';
import { converge, ENOUGH, type Done } from './waiting';

export interface RowActions {
  /** 新建主题、移动到：at 是点的那颗按钮，小面板贴着它开 */
  create(row: WaitingCell, at: HTMLElement): void;
  move(row: WaitingCell, at: HTMLElement): void;
  join(row: WaitingCell): void;
  drop(row: WaitingCell): void;
  trunk(row: WaitingCell, trunk: WaitingTrunk): void;
  undo(row: WaitingCell, done: Done): void;
  openItem(item: SourceItem): void;
  openTopic(id: string): void;
}

export function WaitingRow({ row, trunk, done, actions }: { row: WaitingCell; trunk: WaitingTrunk | undefined; done: Done | undefined; actions: RowActions }) {
  const near = row.near[0];
  const pitch = { row: tokenPx('--kb-wt-row'), gap: tokenPx('--sp-16'), head: tokenPx('--sp-20') };
  // 名字和叶子对齐
  const lead = Math.max(0, converge(row.sources.length, pitch).leaf - tokenPx('--sp-16'));
  const state = !done ? 'open' : done.gone ? 'gone' : 'done';
  const at = (event: MouseEvent<HTMLButtonElement>) => event.currentTarget;
  return (
    <article className="kb-wt" data-row={row.id} data-state={state} aria-label={row.name}>
      <ol className="kb-wt-src">
        {row.sources.map((item) => {
          const said = row.claims.find((claim) => claim.item === item.key);
          return (
            <li key={item.key}>
              <button type="button" className="part-focus" disabled={!reachable(item)} onClick={() => actions.openItem(item)}>
                <Source item={item} />
                <em>{said?.text || item.title}</em>
              </button>
            </li>
          );
        })}
      </ol>
      <Converge count={row.sources.length} state={state} />
      <div className="kb-wt-to" style={{ '--kb-wt-lead': `${lead}px` } as CSSProperties}>
        <h3>{row.name}</h3>
        {done ? (
          <p className="kb-wt-done">
            {done.text}
            <Button size="sm" autoFocus busy={!done.turn} onClick={() => actions.undo(row, done)}>
              撤销
            </Button>
          </p>
        ) : (
          <>
            <p>{row.why}</p>
            {near && (
              <p className="kb-wt-near">
                相近主题
                <button type="button" className="part-focus" onClick={() => actions.openTopic(near.id)}>
                  {near.name}
                </button>
              </p>
            )}
            <div className="kb-wt-acts">
              <Button size="sm" variant={row.sources.length >= ENOUGH ? 'primary' : 'secondary'} onClick={(event) => actions.create(row, at(event))}>
                新建主题
              </Button>
              {trunk && (
                <Button size="sm" onClick={() => actions.trunk(row, trunk)}>
                  新增主干「{trunk.name}」
                </Button>
              )}
              {near && (
                <Button size="sm" onClick={() => actions.join(row)}>
                  归入相近主题
                </Button>
              )}
              <Button size="sm" onClick={(event) => actions.move(row, at(event))}>
                移动到
              </Button>
              <Button size="sm" onClick={() => actions.drop(row)}>
                不归类
              </Button>
            </div>
          </>
        )}
      </div>
    </article>
  );
}
