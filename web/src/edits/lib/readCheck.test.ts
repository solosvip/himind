// 每日检查那张单子怎么摆、最上面那句怎么写（助手第 09 张）。
import { expect, test } from 'vitest';
import type { EditBatch, EditLooked, EditRow } from '../../bridge';
import { askedIn, checkText, groupsOf, laterText, lookedText } from './readCheck';

const row = (id: number, state: EditRow['state'], over: Partial<EditRow> = {}) => ({ id, state, item: null, prompt: null, known: null, ...over }) as EditRow;
const [item, prompt] = [{ item: 7 }, { prompt: { id: 3, title: '蓝色的船' } }];
const known = { known: { topic: 'n1', name: '纸船', claim: null, said: null, section: null, passage: null } };
const looked = (over: Partial<EditLooked> = {}): EditLooked => ({ items: 20, prompts: 3, claims: 6, more: false, ...over });
const sheet = (rows: EditRow[], over: Partial<EditBatch> = {}) => ({ state: 'done', problem: null, looked: looked(), rows, ...over }) as EditBatch;

test('收藏、提示词、知识库各一组，没有的那组不列', () => {
  const named = (rows: EditRow[]) => groupsOf({ rows }).map((one) => `${one.name} ${one.rows.map((had) => had.id)}`);
  expect(named([row(1, 'asked', item), row(2, 'done', item), row(3, 'asked', prompt), row(4, 'declined', known)])).toEqual(['收藏 1,2', '提示词 3', '知识库 4']);
  expect(named([row(4, 'asked', known)])).toEqual(['知识库 4']);
});

test('「几处都改」只算还没点的（防：点过不改的也一起改了）', () => {
  expect(askedIn({ rows: [row(1, 'asked'), row(2, 'declined'), row(3, 'done'), row(4, 'asked')] })).toEqual([1, 4]);
});

test('看了什么：没有的那样不写', () => {
  expect(lookedText(looked())).toBe('20 条新收藏、3 条新提示词、6 句知识库新内容');
  expect([lookedText(looked({ prompts: 0, claims: 0 })), lookedText(looked({ items: 0, prompts: 0 }))]).toEqual(['20 条新收藏', '6 句知识库新内容']);
});

test('最上面那句：几处等着点、都点过了、没有不对的、没看完的，各是各的说法', () => {
  const short = { looked: looked({ prompts: 0, claims: 0 }) };
  expect(checkText(sheet([row(1, 'asked'), row(2, 'done')], short))).toBe('已检查 20 条新收藏，1 处可能有误。');
  expect(checkText(sheet([row(1, 'declined'), row(2, 'done')], short))).toBe('已检查 20 条新收藏，列出的都已处理。');
  expect(checkText(sheet([], short))).toBe('已检查 20 条新收藏，没有发现问题。');
  expect(checkText(sheet([], { looked: looked({ prompts: 0, claims: 0, more: true }) }))).toBe('已检查 20 条新收藏，没有发现问题。其余的下次检查。');
  expect(checkText(sheet([], { ...short, state: 'running' }))).toBe('正在检查 20 条新收藏……');
  expect(checkText(sheet([row(1, 'asked')], { ...short, state: 'failed', problem: '余额不足。' })), '防：没看完却写「没有发现问题」')
    .toBe('没有检查完：余额不足。1 小时后自动重试。1 处可能有误。');
  expect(checkText(sheet([], { ...short, state: 'stopped' }))).toBe('没有检查完，稍后继续。');
});

test('单子是前天的、昨天又看过没有新的：写一句；同一天的不写', () => {
  const day = (n: number) => new Date(2026, 11, n, 21), now = day(31);
  expect(laterText({ beganAt: day(28) }, { checkedAt: day(30) }, now)).toMatch(/再次检查，没有新内容。$/);
  expect(laterText({ beganAt: day(30) }, { checkedAt: day(30) }, now)).toBeNull();
  expect(laterText({ beganAt: day(30) }, { checkedAt: null }, now)).toBeNull();
});
