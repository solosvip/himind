// 一页最上面那句，右边是整批撤销、撤完了整批再改一次。正在归类的不出：做完、停下了才撤得了。
import { StatusDot } from '../../parts';
import type { EditBatch } from '../../bridge';
import type { EditFeed } from './editFeed';
import { turnsOf } from './readEdits';

export function Lead({ feed, batch, children }: { feed: EditFeed; batch: EditBatch; children: string }) {
  const { done, undone } = turnsOf(batch), running = batch.state === 'running';
  return (
    <p className="ed-lead" role="status">
      <span>{running && <StatusDot state="running" />}{children}</span>
      {!running && done > 0 && <button type="button" className="ed-all part-focus" onClick={() => void feed.undo()}>全部撤销</button>}
      {!running && !done && undone > 0 && <button type="button" className="ed-all part-focus" onClick={() => void feed.redo()}>全部再改一次</button>}
    </p>
  );
}
