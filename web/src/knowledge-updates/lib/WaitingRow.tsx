// 待归类里的一项：左边是哪几条收藏说的（点了去看那一条），中间线收拢到叶子上，右边是叫什么、为什么没放、能怎么办。
import type { CSSProperties, MouseEvent } from 'react';
import type { Nearby, SourceItem, WaitingCell, WaitingTrunk } from '../../bridge';
import type { Target } from '../../knowledge-tree';
import { reachable, Source } from '../../library';
import { Button, tokenPx } from '../../parts';
import { Converge } from './Converge';
import { nearest, nearName } from './places';
import { converge, ENOUGH, type Done } from './waiting';

export interface RowActions {
  /** 新建主题、移动到：at 是点的那颗按钮，小面板贴着它开 */
  create(row: WaitingCell, at: HTMLElement): void;
  move(row: WaitingCell, at: HTMLElement): void;
  join(row: WaitingCell, topic: Nearby): void;
  drop(row: WaitingCell): void;
  /** 等着这根主干的几项一起办 */
  trunk(trunk: WaitingTrunk): void;
  undo(done: Done): void;
  openItem(item: SourceItem): void;
  open(target: Target): void;
}

export function WaitingRow({ row, trunk, done, room, actions }: {
  row: WaitingCell;
  /** 等着的那根新主干 */
  trunk: WaitingTrunk | undefined;
  done: Done | undefined;
  /** 树上有没有主干、有没有主题：一根都没有时，「新建主题」「移动到」点开是空的，不出 */
  room: { trunks: boolean; topics: boolean };
  actions: RowActions;
}) {
  const near = nearest(row.near), topic = near?.kind === 'topic' ? near : null;
  const pitch = { row: tokenPx('--kb-wt-row'), gap: tokenPx('--sp-16'), head: tokenPx('--sp-20') };
  // 名字这一行的正中和叶子对齐：只有一条收藏时名字比左边那一行高，要往上提一点
  const lead = converge(row.sources.length, pitch).leaf - tokenPx('--sp-16');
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
            <Button autoFocus={done.byKey} busy={!done.turn} onClick={() => actions.undo(done)}>
              撤销
            </Button>
          </p>
        ) : (
          <>
            <p>{row.why}</p>
            {near && (
              <p className="kb-wt-near">
                {topic ? '相近主题' : '建议位置'}
                <button type="button" className="part-focus" onClick={() => actions.open({ kind: topic ? 'topic' : 'node', id: near.id })}>
                  {nearName(near)}
                </button>
              </p>
            )}
            {trunk && (
              <p className="kb-wt-near">
                收录范围<span>{trunk.takes}</span>
              </p>
            )}
            <div className="kb-wt-acts">
              {trunk && (
                <Button variant="primary" onClick={() => actions.trunk(trunk)}>
                  新增主干「{trunk.name}」
                </Button>
              )}
              {room.trunks && (
                <Button variant={!trunk && row.sources.length >= ENOUGH ? 'primary' : 'secondary'} onClick={(event) => actions.create(row, at(event))}>
                  新建主题
                </Button>
              )}
              {topic && (
                <Button onClick={() => actions.join(row, topic)}>
                  归入相近主题
                </Button>
              )}
              {room.topics && (
                <Button onClick={(event) => actions.move(row, at(event))}>
                  移动到
                </Button>
              )}
              <Button onClick={() => actions.drop(row)}>
                不归类
              </Button>
            </div>
          </>
        )}
      </div>
    </article>
  );
}
