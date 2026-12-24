// 「管理拆解方向」窗口里填的东西和存着的方向怎么对：打开时照方向填，保存时只发真改过的几样。只有计算。
import type { Direction, Directions, EntryUse, KnowledgeChange } from '../../bridge';

/** 拆出来的主要拿来做什么（列表照它排） */
export const USE_OPTIONS: readonly { value: EntryUse; label: string }[] = [
  { value: 'look', label: '查阅' },
  { value: 'copy', label: '复制' },
  { value: 'read', label: '阅读' },
  { value: 'pick', label: '挑选' },
  { value: 'open', label: '打开' },
];

export type Words = Directions['words'];

export interface DirectionForm {
  name: string;
  when: string;
  whenNot: string;
  use: EntryUse;
  preset: boolean;
  settles: boolean;
  body: string;
  /** 列表照哪一张词表分组；空是不分组 */
  group: string;
  /** 那张词表里的词，用「、」隔开 */
  words: string;
  /** 要用户填的几格 */
  blanks: Readonly<Record<string, string>>;
}

const EMPTY: DirectionForm = { name: '', when: '', whenNot: '', use: 'read', preset: false, settles: false, body: '', group: '', words: '', blanks: {} };

/** 按「、」和换行拆开，空的丢掉 */
export const splitWords = (text: string) => text.split(/[、\n]/).map((word) => word.trim()).filter(Boolean);

export const wordsOf = (words: Words, group: string) => words.find((list) => list.name === group)?.items.join('、') ?? '';

/** d 是 null：新建 */
export function formOf(d: Direction | null, words: Words): DirectionForm {
  if (!d) return EMPTY;
  return {
    name: d.name,
    when: d.when,
    whenNot: d.whenNot ?? '',
    use: d.use,
    preset: d.preset,
    settles: d.settles,
    body: d.body,
    group: d.group ?? '',
    words: wordsOf(words, d.group ?? ''),
    blanks: Object.fromEntries((d.blanks ?? []).map((blank) => [blank.name, blank.text ?? ''])),
  };
}

/** 保存前先看：没填名称、没写说明 */
export const missing = (form: DirectionForm) => (!form.name.trim() ? '请填写名称' : !form.body.trim() ? '请填写说明' : null);

/** 要发的几样，照这个先后发：名称排第一个（重名时别的都还没动） */
export function changesOf(id: string, before: DirectionForm, now: DirectionForm, words: Words): KnowledgeChange[] {
  const changes: KnowledgeChange[] = [];
  const text = (field: string, from: string, to: string) => {
    if (from.trim() !== to.trim()) changes.push({ op: 'edit', id, field, text: to.trim() });
  };
  text('name', before.name, now.name);
  text('when', before.when, now.when);
  text('when_not', before.whenNot, now.whenNot);
  text('use', before.use, now.use);
  if (before.preset !== now.preset) changes.push({ op: 'edit', id, field: 'preset', on: now.preset });
  if (before.settles !== now.settles) changes.push({ op: 'edit', id, field: 'settles', on: now.settles });
  text('body', before.body, now.body);
  text('group', before.group, now.group);
  const list = splitWords(now.words).join('、');
  if (now.group && list !== wordsOf(words, now.group)) changes.push({ op: 'edit', id: 'words', field: now.group, text: list });
  for (const [name, value] of Object.entries(now.blanks)) text(name, before.blanks[name] ?? '', value);
  return changes;
}
