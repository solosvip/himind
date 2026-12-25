// 自己改介绍和标签的那张表单里的字（GitHub这条线第 13 张）。放在页面外面、一个项目一份：改到一半点开别的项目，回来还在。
import { useSyncExternalStore } from 'react';
import type { IntroEdit, IntroPart, ProjectIntro } from '../../bridge';
import { createStore } from '../../parts';

export interface IntroForm {
  line: string;
  about: string;
  /** 一行一条 */
  abilities: string;
  scenes: string;
  tags: string[];
  tech: string[];
  /** 以前自己改过、这回说不再保留的 */
  release: IntroPart[];
}

/** 用途标签、技术标签各最多几个、一个最多几个字（和后台 Library+IntroEdit 一样） */
export const MAX_TAGS = 4;
export const MAX_TAG_LENGTH = 20;

/** 介绍里的几样各叫什么，照点开看到的先后 */
export const PART_NAMES: Record<IntroPart, string> = {
  line: '一句话介绍', about: '是什么', abilities: '能做什么', scenes: '什么时候用得上', tags: '用途标签', tech: '技术标签',
};

export const formOf = (intro: ProjectIntro | null): IntroForm => ({
  line: intro?.line ?? '',
  about: intro?.about ?? '',
  abilities: (intro?.abilities ?? []).join('\n'),
  scenes: (intro?.scenes ?? []).join('\n'),
  tags: intro?.tags ?? [],
  tech: intro?.tech ?? [],
  release: [],
});

const lines = (text: string) => text.split('\n').map((line) => line.trim()).filter(Boolean);

export const editOf = ({ line, about, abilities, scenes, tags, tech, release }: IntroForm): IntroEdit =>
  ({ line: line.trim(), about: about.trim(), abilities: lines(abilities), scenes: lines(scenes), tags, tech, release });

/** 有没有改了还没保存的 */
export function isChanged(form: IntroForm, intro: ProjectIntro | null): boolean {
  return JSON.stringify(editOf(form)) !== JSON.stringify(editOf(formOf(intro)));
}

/** 同一个标签：不分大小写、全角半角，不管空格 */
export const sameTag = (a: string, b: string) => tagKey(a) === tagKey(b);
const tagKey = (tag: string) => tag.normalize('NFKC').toLowerCase().replace(/\s+/gu, '');

interface Editing {
  forms: ReadonlyMap<number, IntroForm>;
  /** 菜单里点了「编辑介绍」，等这个项目点开、读出来再摊开表单 */
  wanted: number | null;
}
const store = createStore<Editing>({ forms: new Map(), wanted: null });

export const askEdit = (id: number) => store.set({ ...store.get(), wanted: id });

export function openForm(id: number, intro: ProjectIntro | null) {
  const { forms } = store.get();
  store.set({ forms: forms.has(id) ? forms : new Map(forms).set(id, formOf(intro)), wanted: null });
}

/** 改几样；这张表单已经收起来的不管 */
export function changeForm(id: number, change: (form: IntroForm) => Partial<IntroForm>) {
  const { forms } = store.get(), form = forms.get(id);
  if (form) store.set({ ...store.get(), forms: new Map(forms).set(id, { ...form, ...change(form) }) });
}

export const readForm = (id: number) => store.get().forms.get(id);

export function closeForm(id: number) {
  const forms = new Map(store.get().forms);
  forms.delete(id);
  store.set({ ...store.get(), forms });
}

export function useIntroForm(id: number) {
  const { forms, wanted } = useSyncExternalStore(store.subscribe, store.get);
  return { form: forms.get(id) ?? null, wanted: wanted === id };
}
