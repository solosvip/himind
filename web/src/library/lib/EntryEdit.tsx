// 条目页上改一栏字：和主题页同一套框。题目原地变成框（回车或点别处存），能写几行的跟着字长（⌘回车存）；Esc 取消。
import type { WindowShell } from '../../bridge';
import { Editor, TitleInput, useChange } from '../../topic-page';
import { setEditing, useEditing } from './editing';

interface Props {
  shell: WindowShell;
  id: string;
  field: 'title' | 'summary';
  value: string;
  /** 改的是页面上那个大题目 */
  big?: boolean;
}

const NAMES = { title: '标题', summary: '摘要' } as const;

export function EntryEdit({ shell, id, field, value, big }: Props) {
  const draft = useEditing()?.draft;
  const run = useChange(shell);
  const cancel = () => setEditing(null);
  const save = async (text: string) => {
    if (text !== value) await run({ op: 'edit', id, field, text }, { label: '接着改', run: () => setEditing({ id, field, draft: text }) });
    cancel();
  };
  if (big) return <TitleInput label={NAMES[field]} value={value} draft={draft} onSave={(text) => void save(text)} onCancel={cancel} />;
  return <Editor label={NAMES[field]} value={draft ?? value} onSave={(text) => void save(text)} onCancel={cancel} />;
}
