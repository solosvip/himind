import { expect, test } from 'vitest';
import type { Prompt, PromptCategory, WindowShell } from '../../bridge';
import { findPrompts } from './finding';

const category = (id: number, kind: PromptCategory['kind'], name: string): PromptCategory => ({ id, kind, name, rest: false, own: false });
const prompt = (id: number, kind: Prompt['kind'], title: string, day: number): Prompt => ({
  id, kind, category: kind === 'text' ? 4 : 1, filed: false, title, line: null, text: '', foreign: false, chinese: null, translation: null, model: null,
  references: 0, slots: [], segments: [], media: [], item: id, source: 'x', author: '', handle: null, url: '', published: null,
  saved: new Date(Date.UTC(2026, 11, day)), starred: false, heard: null, collection: null, steps: [], trashed: null,
});
const shell = {
  prompts: {
    list: async () => ({
      ok: true,
      value: {
        categories: [category(1, 'image', '海报'), category(4, 'text', '写作')], coming: [], stopped: null, unset: false, manual: false,
        prompts: [prompt(1, 'image', '纸船漂在海上', 3), prompt(2, 'text', '给纸船写一段说明', 9), prompt(3, 'image', '灯塔', 5)],
      },
    }),
  },
  subscribe: () => () => {},
  lookup: async () => ({ ok: true, value: [] }),
} as unknown as WindowShell;

test('四类一起找，新存的在前；每个词都要有；没打字的不找（防：没去过提示词页时一条都找不到）', async () => {
  const ids = async (q: string) => (await findPrompts(shell, q)).map((one) => one.id);
  expect(await ids('纸船')).toEqual([2, 1]);
  expect(await ids('纸船 说明')).toEqual([2]);
  expect(await ids('  ')).toEqual([]);
});
