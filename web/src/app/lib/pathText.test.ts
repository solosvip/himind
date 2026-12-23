import { expect, test } from 'vitest';
import type { Item } from '../../bridge';
import { pathText, titleOf } from './pathText';

const item = (id: number, over: Partial<Item> = {}) => ({ id, authorHandle: 'amu', authorName: '阿木', lead: `第 ${id} 条`, ...over }) as Item;
const at = (id: number) => ({ id, path: `/Users/me/himind资料库/收藏/X/@amu/2026-10-0${id} 第 ${id} 条/内容.md` });

test('一条：只放路径，粘到终端、对话框里直接能用（规格用户故事 51）', () => {
  // 防：一条也带上标题，粘进终端成了一串打不开的东西
  expect(pathText([item(1)], [at(1)])).toEqual({ text: at(1).path, copied: 1, missing: 0 });
});

test('几条：每条一行，名字、账号、正文开头，再是路径；照列表的先后，不照后台回的先后（规格用户故事 52）', () => {
  const { text, copied, missing } = pathText([item(2), item(1)], [at(1), at(2)]);
  expect(text).toBe(`- 阿木（@amu）「第 2 条」：${at(2).path}\n- 阿木（@amu）「第 1 条」：${at(1).path}`);
  expect([copied, missing]).toEqual([2, 0]);
});

test('没有文件的（只存了链接）：不写，数出来几条没复制；一条都没有是空的', () => {
  // 防：写一个打不开的路径给 AI，或者提示条说「已复制」其实什么都没放
  expect(pathText([item(1), item(2), item(3)], [at(3), at(1)])).toMatchObject({ copied: 2, missing: 1 });
  expect(pathText([item(1), item(2)], [])).toEqual({ text: '', copied: 0, missing: 2 });
  expect(pathText([item(1)], [])).toEqual({ text: '', copied: 0, missing: 1 });
});

test('标题：正文换行收成一行、太长的截到 30 个字加省略号；不知道是谁的只写正文', () => {
  // 防：正文里的换行把一条拆成好几行，AI 认不出哪条是哪条
  expect(titleOf(item(1, { lead: '第一行\n\n第二行' }))).toBe('阿木（@amu）「第一行 第二行」');
  expect(titleOf(item(1, { lead: '字'.repeat(31) }))).toBe(`阿木（@amu）「${'字'.repeat(30)}…」`);
  expect(titleOf(item(1, { authorHandle: '', authorName: '', lead: '只有正文' }))).toBe('「只有正文」');
  expect(titleOf(item(1, { authorName: '', lead: '' }))).toBe('amu（@amu）');
});
