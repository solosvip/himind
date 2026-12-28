import { expect, test } from 'vitest';
import { leadLines } from './leadLines';

/** 一行放得下二十一个字：平常的窗口 */
const lines = (text: string, most = 21) => leadLines(text, most);

test('一行放得下的不断', () => {
  expect(lines('把一封啰唆的信改短一半。')).toEqual(['把一封啰唆的信改短一半。']);
});

test('放不下的在标点后面断，挑两行差不多长的', () => {
  expect(lines('把一个手机功能写成步骤，外婆照着就能点，一步只做一件事。')).toEqual(['把一个手机功能写成步骤，', '外婆照着就能点，一步只做一件事。']);
});

test('顿号两边是并列的几样：附近有别的标点就不在那儿断', () => {
  expect(lines('列出要带的衣服、药品、证件，再按天气删减，最后排成清单。')).toEqual(['列出要带的衣服、药品、证件，', '再按天气删减，最后排成清单。']);
  expect(lines('先问清要去几天住哪里、和谁一起去带不带孩子老人。')).toEqual(['先问清要去几天住哪里、', '和谁一起去带不带孩子老人。']);
});

test('断了还是有一行放不下、或者一个标点都没有的：整句交回去', () => {
  const long = '好，把一整本手写的菜谱照着原来的顺序誊成一份能搜能打印的文档。', bare = '把一整本手写的菜谱照着原来的顺序誊成一份文档';
  expect(lines(long)).toEqual([long]);
  expect(lines(bare)).toEqual([bare]);
});

test('最后那个句号不算能断的地方', () => {
  const text = '把一整本手写的菜谱照着原来的顺序誊好。';
  expect(lines(text, 12)).toEqual([text]);
});

test('英文、数字比汉字窄：混着写的照真宽度算', () => {
  expect(lines('用 README 和 CHANGELOG 写一段更新说明')).toHaveLength(1);
});

test('几行接起来和原来一字不差', () => {
  const text = '读完一本书，出十个能聊起来的问题：由浅到深，最后一个没有标准答案。';
  for (const most of [8, 12, 17, 21, 30]) expect(lines(text, most).join('')).toBe(text);
});
