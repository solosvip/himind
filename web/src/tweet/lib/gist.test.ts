import { describe, expect, it } from 'vitest';
import { gist, LONGEST_LEAD, textWidth } from './gist';

describe('gist', () => {
  it('第一行就是那句，后面的行、空行接成一段；没收尾的行中文空一个字', () => {
    expect(gist('周末把书架重新理了一遍\n\n旧杂志全送人了\n只留下常翻的几本。\n明天去买书立')).toEqual({
      lead: '周末把书架重新理了一遍',
      rest: '旧杂志全送人了\u3000只留下常翻的几本。明天去买书立',
      links: [],
    });
  });

  it('一整段：断在第一句的句号、问号后面；英文断在句点加大写，v0.4 这种不断', () => {
    const one = gist('这是第一句话说得比较长一些好让它超过四十四个字宽才会去找句号在哪里？这是第二句，也写得长一些。');
    expect(one.lead).toBe('这是第一句话说得比较长一些好让它超过四十四个字宽才会去找句号在哪里？');
    expect(one.rest).toBe('这是第二句，也写得长一些。');
    const english = gist('We shipped v0.4 today and it is a really big update for all of our users around the world. Go try it now.');
    expect(english).toMatchObject({
      lead: 'We shipped v0.4 today and it is a really big update for all of our users around the world.',
      rest: 'Go try it now.',
    });
  });

  it('太短的开头和下一行接起来（防列表里一排「兄弟们」「重磅！」）', () => {
    expect(gist('兄弟们\n这个工具真好用').lead).toBe('兄弟们，这个工具真好用');
    expect(gist('重磅！\n新模型来了').lead).toBe('重磅！新模型来了');
    expect(gist('Wow\nThis is great').lead).toBe('Wow This is great');
  });

  it('一句太长的在逗号、冒号处断，不把 1,000 断开；一个标点都没有的整段交给两行收住', () => {
    const long = gist(`前面这半句大概有二十来个字宽正好说完一件事，${'后面还有很多话要说'.repeat(6)}，最后收尾`);
    expect(long.lead).toBe('前面这半句大概有二十来个字宽正好说完一件事');
    expect(long.rest.startsWith('后面还有很多话要说')).toBe(true);
    expect(gist(`涨到了 1,000 万美元${'字'.repeat(70)}`).lead).toBe(`涨到了 1,000 万美元${'字'.repeat(70)}`);
    const plain = '字'.repeat(200);
    expect(gist(plain)).toEqual({ lead: plain, rest: '', links: [] });
  });

  it('网址抽出来写成短的、不重复，话里不留', () => {
    expect(gist('看这个 https://www.github.com/a/b\nhttps://example.com https://www.github.com/a/b')).toEqual({
      lead: '看这个',
      rest: '',
      links: ['github.com/a/b', 'example.com'],
    });
  });

  it('网址只去掉前后的零碎，不在中间截断（放不下由那一行自己收住）', () => {
    expect(gist('https://github.com/someone/a-very-long-repository-name-here/').links).toEqual(['github.com/someone/a-very-long-repository-name-here']);
  });

  it('只有网址、只有表情、空的：不露空话，也不出错', () => {
    expect(gist('https://example.com/x')).toEqual({ lead: '', rest: '', links: ['example.com/x'] });
    expect(gist('🔥🔥🔥\n———')).toEqual({ lead: '', rest: '', links: [] });
    expect(gist('')).toEqual({ lead: '', rest: '', links: [] });
  });

  it('行首的项目记号、行尾的表情冒号去掉，1.5 这种数不当成序号', () => {
    expect(gist('👇 下面是三个办法：\n1. 先装好\n2、再打开\n1.5 倍速播放')).toMatchObject({ lead: '下面是三个办法', rest: '先装好\u3000再打开\u30001.5 倍速播放' });
  });

  it('露出来的那句放得进两行（除了一个标点都没有的）', () => {
    const texts = ['前面说了一句，' + '接着又说了好长好长的一句，'.repeat(8), 'A long sentence, '.repeat(12)];
    for (const text of texts) expect(textWidth(gist(text).lead)).toBeLessThanOrEqual(LONGEST_LEAD);
  });
});
