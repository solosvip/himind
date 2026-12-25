import { expect, test } from 'vitest';
import type { ProjectIntro } from '../../bridge';
import { changeForm, closeForm, editOf, formOf, isChanged, openForm, readForm, sameTag } from './introForm';

const intro: ProjectIntro = {
  line: '一句命令开关台灯', about: '装好以后打一句命令。', abilities: ['开灯', '关灯'], scenes: ['半夜写代码'], usage: null, aliases: [], tags: ['开发工具'],
  tech: ['Swift'], edited: ['line'],
};

test('打开又不动，不算改过；一行一条，空行、两头的空格不算（防：多按一个回车就记成自己改的）', () => {
  const form = formOf(intro);
  expect(isChanged(form, intro)).toBe(false);
  expect(isChanged({ ...form, abilities: ' 开灯\n\n关灯 \n', line: '一句命令开关台灯 ' }, intro)).toBe(false);
  expect(editOf({ ...form, scenes: '半夜写代码\n出门以后' }).scenes).toEqual(['半夜写代码', '出门以后']);
  expect(isChanged({ ...form, tags: [] }, intro)).toBe(true);
  expect(isChanged({ ...form, release: ['line'] }, intro)).toBe(true);
  expect(isChanged(formOf(null), null)).toBe(false);
});

test('改到一半点开别的项目，回来还在；再点一次「编辑」不把改的冲掉；收起来以后晚到的改动不管', () => {
  openForm(7, intro);
  changeForm(7, () => ({ line: '床头那盏灯的开关' }));
  openForm(8, null);
  openForm(7, intro);
  expect(readForm(7)?.line).toBe('床头那盏灯的开关');
  closeForm(7);
  changeForm(7, () => ({ line: '晚到的' }));
  expect(readForm(7)).toBeUndefined();
  expect(readForm(8)).toEqual(formOf(null));
  closeForm(8);
});

test('同一个标签：大小写、全角半角、空格不一样也算（防：表里有「AI 编程」又新建一个「ai编程」）', () => {
  expect([sameTag('AI 编程', 'ai编程'), sameTag('ＡＩ 编程', 'AI编程'), sameTag('AI 编程', 'AI 绘画')]).toEqual([true, true, false]);
});
