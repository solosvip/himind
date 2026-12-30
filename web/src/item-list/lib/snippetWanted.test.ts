// 搜索结果里那一行要不要露出「搜到的那句」（待定第 44 张）：照字估的那一半（量的那一半在网页检查 searchPanel.sh）
import { describe, expect, test } from 'vitest';
import type { Item } from '../../bridge';
import { articleVisible, snippetWanted, tweetVisible } from './snippetWanted';

const item = (patch: Partial<Item>): Item => ({
  id: 1, source: 'x', url: '', authorId: 'a', authorHandle: 'theamudesk', authorName: 'AMU DESK', avatar: null, lead: 'A slow morning routine for busy people',
  media: [], stats: null, needsCompletion: false, read: false, starred: false, categories: [], trashed: false, savedAt: new Date(0), publishedAt: new Date(0),
  snippet: '…then I ask Claude to sort the rest of the list for me.', ...patch,
});
const tweet = (one: Item, marks: readonly string[] | undefined) => snippetWanted(one, marks, tweetVisible(one));

describe('推文那一行露不露搜到的那句', () => {
  test('行上看不到搜到的词（长文正文里才有）：露（防：搜 claude 搜出来的看不出为什么）', () => {
    expect(tweet(item({}), ['claude'])).toBe(true);
  });
  test('名字、@账号、正文里看得见：不露（防：每一行下面都多一句重复的）', () => {
    expect(tweet(item({ lead: '我天天用 Claude' }), ['claude'])).toBe(false);
    expect(tweet(item({}), ['amu'])).toBe(false);
    expect(tweet(item({}), ['amudesk'])).toBe(false);
  });
  test('几个词有一个看得见就不露', () => {
    expect(tweet(item({}), ['claude', 'routine'])).toBe(false);
  });
  test('只露几行：词在后面露不出来的地方，多那一句；在前面、在网址里看得见的，不多', () => {
    const long = '字'.repeat(400);
    expect(tweet(item({ lead: `第一句\n${long}Claude` }), ['claude'])).toBe(true);
    expect(tweet(item({ lead: `Claude 真好用\n${long}` }), ['claude'])).toBe(false);
    expect(tweet(item({ lead: `第一句\nClaude ${long}` }), ['claude'])).toBe(false);
    expect(tweet(item({ lead: '看这个 https://claude.ai/new' }), ['claude'])).toBe(false);
  });
  test('打的是一句话，没有词可标黄：那句行上看不全的露，整个看得见的不露（防：短推文下面又写一遍一样的）', () => {
    const asked = ['旧雨伞换伞骨要花多少钱'];
    expect(tweet(item({ lead: '本周读到的十件事', snippet: '…旧雨伞换伞骨一共花了十二块…' }), asked)).toBe(true);
    expect(tweet(item({ lead: '旧雨伞换伞骨\n一共花了 十二块', snippet: '旧雨伞换伞骨 一共花了 十二块' }), asked)).toBe(false);
  });
  test('不搜、后台没给那句：不露', () => {
    expect(tweet(item({}), undefined)).toBe(false);
    expect(tweet(item({}), [])).toBe(false);
    expect(tweet(item({ snippet: undefined }), ['claude'])).toBe(false);
  });
});

describe('文章那一行露不露搜到的那句', () => {
  const article = item({ source: 'wechat', lead: '标题', article: { title: '一篇讲工具的文章', summary: '摘要里说了 AI 编程', where: null, generating: false } });
  test('标题、摘要、作者名里看得见：不露', () => {
    expect(snippetWanted(article, ['工具'], articleVisible(article))).toBe(false);
    expect(snippetWanted(article, ['编程'], articleVisible(article))).toBe(false);
    expect(snippetWanted(article, ['amu'], articleVisible(article))).toBe(false);
  });
  test('只在正文里：露', () => {
    expect(snippetWanted(article, ['claude'], articleVisible(article))).toBe(true);
  });
});
