// 助手改过的一批（助手第 07 张）：归过类的分四格看（SortPage），点名改的一条一行、底下写着改了什么（ChangePage），以前每日检查列的里面改过的（CheckPage）。
// 都是改好了再列出来，一处处撤得回去。
import { Failed } from '../../library';
import { ChangePage } from './ChangePage';
import { CheckPage } from './CheckPage';
import type { EditPageProps } from './props';
import { SortPage } from './SortPage';
import { useEdit } from './useEdit';
import '../../styles/editPage.css';
import './edits.css';

export function EditPage({ feed, ...rest }: EditPageProps) {
  const { batch, state, view } = useEdit(feed);
  if (batch?.kind === 'check') return <CheckPage {...{ feed, batch, ...rest }} sheet={null} />;
  if (batch) return batch.kind === 'sort' ? <SortPage {...{ feed, batch, view, ...rest }} /> : <ChangePage {...{ feed, batch, ...rest }} />;
  if (state.status === 'loading') return null;
  return <Failed title="无法打开这一批改动" offline={state.status === 'offline'} message={state.message ?? ''} again={feed.again} />;
}
