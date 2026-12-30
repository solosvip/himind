// 待归类里等着放的几页：没地方放的一摞（整摞放好，或者只拿走其中一页），可能是同一样东西的两页（合成一页，或者说不是）。
// 和一格收藏同一副样子（WaitingRow）：左边是哪几页，线收拢到叶子上，右边是放到哪、为什么、能怎么办。
import type { CSSProperties, ReactNode } from 'react';
import type { LoosePage, WaitingStack, WaitingTwin } from '../../bridge';
import { pathText } from '../../knowledge';
import { Button, RowButton, tokenPx } from '../../parts';
import { Converge } from './Converge';
import { DoneLine } from './DoneLine';
import { converge, type Done } from './waiting';

export interface LooseActions {
  open(page: LoosePage): void;
  /** 新增一根主干，整摞放上去 */
  trunk(stack: WaitingStack): void;
  /** 整摞放到最近的那一处下面 */
  near(stack: WaitingStack): void;
  /** 整摞放到别处：小面板贴着 at 开 */
  elsewhere(stack: WaitingStack, at: HTMLElement): void;
  /** 只把其中一页放到别处 */
  one(page: LoosePage, stack: WaitingStack, at: HTMLElement): void;
  merge(twin: WaitingTwin): void;
  apart(twin: WaitingTwin): void;
  undo(done: Done): void;
}

const saves = (page: LoosePage) => `${page.items} 条收藏`;
/** 一摞里的一页：下面还归着几页，没有的写几条收藏 */
const stacked = (page: LoosePage) => (page.below ? `下面还有 ${page.below} 页` : saves(page));
/** 一对里的一页：在树上的写它在哪 */
const paired = (page: LoosePage) => (page.path?.length ? `${pathText(page.path)} · ${saves(page)}` : saves(page));

interface LooseRowProps {
  id: string;
  name: string;
  why: string | null;
  pages: readonly LoosePage[];
  /** 页名后面的小字 */
  note(page: LoosePage): string;
  done: Done | undefined;
  onOpen(page: LoosePage): void;
  onUndo(done: Done): void;
  /** 一页右边的按钮 */
  tool?: ((page: LoosePage) => ReactNode) | undefined;
  /** 按住能拖的那几页各写哪个号 */
  gripOf?: ((page: LoosePage) => number | undefined) | undefined;
  children: ReactNode;
}

function LooseRow({ id, name, why, pages, note, done, onOpen, onUndo, tool, gripOf, children }: LooseRowProps) {
  const pitch = { row: tokenPx('--kb-wt-row'), gap: tokenPx('--sp-16'), head: tokenPx('--sp-20') };
  const lead = converge(pages.length, pitch).leaf - tokenPx('--sp-16');
  const state = !done ? 'open' : done.gone ? 'gone' : 'done';
  return (
    <article className="kb-wt kb-wt-loose" data-row={id} data-state={state} aria-label={name}>
      <ol className="kb-wt-src">
        {pages.map((page) => (
          <li key={page.id} data-page={page.id} data-item-id={gripOf?.(page)}>
            <button type="button" className="part-focus" data-drag-ok onClick={() => onOpen(page)}>
              <span className="kb-wt-page">
                <b>{page.name}</b>
                <small>{note(page)}</small>
              </span>
              {page.line && <em>{page.line}</em>}
            </button>
            {!done && tool?.(page)}
          </li>
        ))}
      </ol>
      <Converge count={pages.length} state={state} />
      <div className="kb-wt-to" style={{ '--kb-wt-lead': `${lead}px` } as CSSProperties}>
        <h3>{name}</h3>
        {done ? <DoneLine done={done} onUndo={onUndo} /> : (
          <>
            {why && <p>{why}</p>}
            <div className="kb-wt-acts">{children}</div>
          </>
        )}
      </div>
    </article>
  );
}

export function StackRow({ stack, done, room, gripOf, actions }: {
  stack: WaitingStack;
  done: Done | undefined;
  /** 树上有没有能放的地方 */
  room: boolean;
  gripOf(page: LoosePage): number | undefined;
  actions: LooseActions;
}) {
  const { id, name, why, near, pages } = stack;
  // 只有一页的，整摞就是它
  const tool = room && pages.length > 1
    ? (page: LoosePage) => <RowButton icon="folder" size="sm" label="放到别处" onClick={(event) => actions.one(page, stack, event.currentTarget)} />
    : undefined;
  return (
    <LooseRow {...{ id, why, pages, done, tool, gripOf }} name={name ?? '位置待定'} note={stacked} onOpen={actions.open} onUndo={actions.undo}>
      {name && (
        <Button variant="primary" onClick={() => actions.trunk(stack)}>
          新增主干「{name}」
        </Button>
      )}
      {near && (
        <Button variant={name ? 'secondary' : 'primary'} onClick={() => actions.near(stack)}>
          放到「{near.name}」下面
        </Button>
      )}
      {room && (
        <Button variant={name || near ? 'secondary' : 'primary'} onClick={(event) => actions.elsewhere(stack, event.currentTarget)}>
          {name || near ? '放到别处' : '选择位置'}
        </Button>
      )}
    </LooseRow>
  );
}

export function TwinRow({ id, twin, done, actions }: { id: string; twin: WaitingTwin; done: Done | undefined; actions: LooseActions }) {
  // 合成以后叫后一页的名字
  const name = twin.pages.at(-1)!.name;
  return (
    <LooseRow {...{ id, name, done }} why={twin.why} pages={twin.pages} note={paired} onOpen={actions.open} onUndo={actions.undo}>
      <Button variant="primary" onClick={() => actions.merge(twin)}>
        合成一页
      </Button>
      <Button onClick={() => actions.apart(twin)}>不是同一样</Button>
    </LooseRow>
  );
}
