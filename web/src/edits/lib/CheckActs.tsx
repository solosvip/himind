// 每日检查列的一处后面：「不改」「改」；点了不改的一颗放回单子，改了的和别的改动一样能标注、能撤（Turn）。
import type { MouseEvent } from 'react';
import { Button, RowButton } from '../../parts';
import type { EditFeed } from './editFeed';
import { Turn, type TurnProps } from './Turn';

export function CheckActs({ feed, row, title }: Pick<TurnProps, 'title'> & { feed: EditFeed; row: TurnProps['rows'][number] }) {
  /** 用键盘点的：这两颗换掉以后，焦点留在这一处 */
  const act = (run: () => Promise<void>) => async (event: MouseEvent<HTMLElement>) => {
    const keyed = event.detail === 0, here = event.currentTarget.closest('.ck-acts');
    await run();
    if (keyed) requestAnimationFrame(() => here?.querySelector('button')?.focus({ preventScroll: true }));
  };
  return (
    <span className="ck-acts">
      {row.state === 'asked' ? (
        <>
          <Button size="sm" onClick={act(() => feed.decline([row.id], true))}>不改</Button>
          <Button size="sm" onClick={act(() => feed.redo([row.id]))}>改</Button>
        </>
      ) : row.state === 'declined' ? (
        <span className="ed-acts"><RowButton size="sm" icon="undo" label="放回单子" onClick={act(() => feed.decline([row.id], false))} /></span>
      ) : <Turn {...{ feed, title }} rows={[row]} />}
    </span>
  );
}
