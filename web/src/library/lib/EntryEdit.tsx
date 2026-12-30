// 条目页上改一栏字：和主题页同一套框。题目原地变成框（回车或点别处存），能写几行的跟着字长（⌘回车存）；Esc 取消。
import type { WindowShell } from '../../bridge';
import { Editor, startEditing, stopEditing, TitleInput, useChange, useEditing } from '../../topic-page';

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
  const open = useEditing(field, id);
  const run = useChange(shell);
  const cancel = () => stopEditing(field, id);
  const save = async (text: string) => {
    if (text !== value) await run({ op: 'edit', id, field, text }, { label: '接着改', run: () => startEditing({ kind: field, id, draft: text }) });
    cancel();
  };
  if (!open) return null;
  if (big) return <TitleInput label={NAMES[field]} value={value} draft={open.draft} onSave={(text) => void save(text)} onCancel={cancel} />;
  return <Editor at={open} label={NAMES[field]} value={value} onSave={(text) => void save(text)} onCancel={cancel} />;
}
