// 办过的一项写着做了什么、能撤销：待归类的一格、没上树的一摞、可能是同一样的一对都用它。
import { Button } from '../../parts';
import type { Done } from './waiting';

export function DoneLine({ done, onUndo }: { done: Done; onUndo(done: Done): void }) {
  return (
    <p className="kb-wt-done">
      {done.text}
      <Button autoFocus={done.byKey} busy={!done.turn} onClick={() => onUndo(done)}>
        撤销
      </Button>
    </p>
  );
}
