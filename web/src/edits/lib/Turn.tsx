// 一处改动后面那两颗：标注（写一句哪里不对）、撤销这一处；撤了的只剩「再改一次」。正在归类的还动不了，那块地方先留着：做完出来时，前面的字不挪。
import type { EditRow } from '../../bridge';
import { RowButton } from '../../parts';
import type { EditFeed } from './editFeed';
import { writeNote } from './notes';

export interface TurnProps {
  feed: EditFeed;
  /** 同一条改了几样的，一起撤、一起说 */
  rows: readonly EditRow[];
  /** 那条收藏、那一类叫什么：写进标注里 */
  title: string;
}

export function Turn({ feed, rows, title }: TurnProps) {
  const batch = feed.batch();
  if (batch?.state === 'running' && batch.kind !== 'check') return <span className="ed-acts"><i /><i /></span>;
  const back = rows.filter((one) => one.state === 'done'), ids = (back.length ? back : rows).map((one) => one.id);
  // 改了几样的，多半是说放得不对
  const about = back.find((one) => one.kind === 'filed') ?? back[0];
  return (
    <span className="ed-acts">
      {about ? <NoteButton {...{ feed, title }} row={about} was={rows.find((one) => one.note !== null)?.note} /> : <i />}
      <RowButton className="ed-turn" size="sm" icon={back.length ? 'undo' : 'retry'} label={back.length ? '撤销这一处' : '再改一次'}
        onClick={() => void (back.length ? feed.undo(ids) : feed.redo(ids))} />
    </span>
  );
}

export function NoteButton({ feed, title, row, was = row.note }: Pick<TurnProps, 'feed' | 'title'> & { row: EditRow; was?: string | null | undefined }) {
  const write = () => writeNote({ batch: feed.id, row: row.id, title, was });
  return <RowButton size="sm" icon="cat-message" label="标注" onMouseDown={(event) => event.preventDefault()} onClick={write} />;
}
