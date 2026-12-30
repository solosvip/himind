// 一处改动后面那颗：撤销这一处，撤了的再改一次。正在归类的还撤不了，那块地方先留着：做完出来时，前面的字不挪。
import type { EditRow } from '../../bridge';
import { RowButton } from '../../parts';
import type { EditFeed } from './editFeed';

export function Turn({ feed, rows }: { feed: EditFeed; rows: readonly EditRow[] }) {
  if (feed.batch()?.state === 'running') return <i className="ed-turn-room" />;
  const back = rows.filter((one) => one.state === 'done'), ids = (back.length ? back : rows).map((one) => one.id);
  return (
    <RowButton className="ed-turn" size="sm" icon={back.length ? 'undo' : 'retry'} label={back.length ? '撤销这一处' : '再改一次'}
      onClick={() => void (back.length ? feed.undo(ids) : feed.redo(ids))} />
  );
}
