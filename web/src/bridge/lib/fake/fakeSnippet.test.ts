// 假外框算的「搜到的那句」和后台 ItemSearch.snippet 一样（待定第 44 张）：例子照 app/Tests/AgentTests/ItemSearchTests.swift 的 snippet 那条，两边谁改了另一边跟着改
import { expect, test } from 'vitest';
import { fakeSnippet } from './fakeSnippet';

test('第一处有词的那一行，名字、@账号不算；词前留 16 个字，一共 120 个字，两头写「…」；没有词、没搜到不给', () => {
  const author = new Set(['Claude 粉丝', '@fan']);
  expect(fakeSnippet('Claude 粉丝\n@fan\n今天天气', ['claude'], author)).toBeUndefined();
  expect(fakeSnippet('Claude 粉丝\n@fan\n长文标题\n正文里说 CLAUDE code 很好用', ['claude'], author)).toBe('正文里说 CLAUDE code 很好用');
  const long = '甲'.repeat(40) + 'Claude' + '乙'.repeat(200);
  expect(fakeSnippet(long, ['claude'], new Set())).toBe('…' + '甲'.repeat(16) + 'Claude' + '乙'.repeat(98) + '…');
  expect(fakeSnippet('前面没有\n乙在前 甲在后', ['甲', '乙'], new Set())).toBe('乙在前 甲在后');
  expect(fakeSnippet('什么都没有', ['claude'], new Set())).toBeUndefined();
  expect(fakeSnippet('claude', [], new Set())).toBeUndefined();
});
