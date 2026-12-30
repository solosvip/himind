import { expect, test } from 'vitest';
import type { Prompt } from '../../bridge';
import { peekOf, squeeze } from './peek';

const peek = (text: string, terms: readonly string[], over: Partial<Prompt> = {}) => peekOf({ title: '', line: null, text, ...over } as Prompt, terms, 400);

test('空行收掉，一段段还是分开的', () => {
  expect(squeeze('先问三句。\n\n  再写一版。 \n最后念一遍。')).toBe('先问三句。\n再写一版。\n最后念一遍。');
});

test('没在搜、搜到的就在开头那几行里：从头露起', () => {
  const text = `把这封信改短。${'留住日期和名字。'.repeat(60)}`;
  expect([peek(text, []).from, peek(text, ['改短']).from, peek(text, ['没写过']).from]).toEqual([0, 0, 0]);
});

test('搜到的在后面：从那一句附近露起（防：搜到了一条，格子里却没有搜的那个词）', () => {
  const text = `${'先把每一段念一遍。'.repeat(60)}\n再把称呼换成对方的名字。`, from = peek(text, ['称呼']).from;
  expect(from).toBeGreaterThan(500);
  expect(text.slice(from, from + 60)).toContain('称呼');
});

test('搜的词只写在「它做什么」那句里的，把那句摆出来；题目、原文里写着的不摆（防：搜出来一条，哪儿都看不到搜的那个词）', () => {
  const its = { title: '每晚一问', line: '睡前挑一件事想清楚' }, said = (...terms: string[]) => peek('今天哪件事没做完？', terms, its).said;
  expect([said(), said('睡前'), said('每晚'), said('没做完'), said('每晚', '想清楚'), said('没写过')])
    .toEqual([null, its.line, null, null, its.line, null]);
});
