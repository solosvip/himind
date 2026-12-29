import { describe, expect, it } from 'vitest';
import { amounts, lastWord, pieces, runs, withDates } from './prose';

const words = (run: { body: readonly { text: string }[]; tail: readonly { text: string }[] }) => [...run.body, ...run.tail].map((one) => one.text).join('');

describe('主题页的一行字', () => {
  it('记号归它前面那一句，排在标点后面', () => {
    const [first, second, rest] = runs('水流得太快，只剩酸[^s1]。一次只拧一格[^s2][^s3]，再尝一杯。');
    expect(first).toMatchObject({ claims: ['s1'] });
    expect(words(first!)).toBe('水流得太快，只剩酸。');
    expect(second).toMatchObject({ claims: ['s2', 's3'] });
    expect(rest).toMatchObject({ claims: null });
  });

  it('号照后台起的写，字母和数字混着，一样认得出（防：记号原样印在正文里）', () => {
    const line = runs('水温先定在 92 度[^sfmx4deyrcr]，再一度一度往上试[^s2h0k9wq31][^s7xvb8n4qte]。');
    expect(line.flatMap((one) => one.claims ?? [])).toEqual(['sfmx4deyrcr', 's2h0k9wq31', 's7xvb8n4qte']);
    expect(line.map(words).join('')).toBe('水温先定在 92 度，再一度一度往上试。');
  });

  it('最后一个词和标点跟记号绑在一起（防：叶子单独掉到下一行，词从中间断开）', () => {
    const [only] = runs('发酸先磨细豆子[^s1]。');
    expect(only!.tail.map((one) => one.text).join('')).toBe('豆子。');
    expect(only!.body.map((one) => one.text).join('')).toBe('发酸先磨细');
  });

  it('末尾是很长的英文词：只绑最后一个字母，不整个挪到下一行（防：一行空出一大截）', () => {
    const [only] = runs('换成 internationalization[^s1]');
    expect(only!.tail.map((one) => one.text).join('')).toBe('n');
  });

  it('加黑、等宽、链接认得出；出处记号不当成链接', () => {
    expect(pieces('用 `15g` 配 **250g**，见 [说明](https://example.org/a)')).toEqual([
      { style: 'text', text: '用 ' },
      { style: 'code', text: '15g' },
      { style: 'text', text: ' 配 ' },
      { style: 'bold', text: '250g' },
      { style: 'text', text: '，见 ' },
      { style: 'link', text: '说明', url: 'https://example.org/a' },
    ]);
  });
});

describe('正文里的日子', () => {
  const said = (text: string) => withDates(text, new Date(2026, 11, 24));

  it('夹在话里的写「12 月 5 日」，和两边的字隔得和别的数一样；不是今年的带上年份（防：页上冒出 2026-12-05 这种写法）', () => {
    expect(said('小林 2026-12-05 比过 10 个')).toBe('小林 12 月 5 日比过 10 个');
    expect(said('价钱是2025-06-10官网标的（2026-12-05）。')).toBe('价钱是 2025 年 6 月 10 日官网标的（12 月 5 日）。');
    expect(said('2026-12-01 到 2026-12-05，Mira 2026-12-06 Lunden')).toBe('12 月 1 日到 12 月 5 日，Mira 12 月 6 日 Lunden');
  });

  it('一格里只有它的，照全应用的写法（防：一格里的字空得比别处开）', () => {
    expect(said('- **3.5 GB**｜小林｜2026-12-11\n- **8 GB**｜2025-06-10[^s1]｜阿木')).toBe('- **3.5 GB**｜小林｜12月11日\n- **8 GB**｜2025年6月10日[^s1]｜阿木');
    expect(said('| 小号 | 2026-12-11 |')).toBe('| 小号 | 12月11日 |');
  });

  it('命令、网址、文件名里的，和不是日子的不动（防：照着敲的命令被改了字）', () => {
    const commands = ['`run --on 2026-12-05`', '```\n2026-12-05 开始\n```', 'https://example.org/2026-12-05', 'notes-2026-12-05', '2026-12-05.txt'];
    for (const one of [...commands, '2026-13-45 试的']) expect(said(one)).toBe(one);
  });
});

describe('数和它的单位', () => {
  const whole = (text: string) => amounts(text).flatMap((one) => (one.whole ? [one.text] : []));

  it('连着，一段范围也连着，拆开以后一个字不少（防：「占 2」落在行尾，「GB」跑到下一行）', () => {
    const text = '约占 2 GB，写了 188 个词，要 21–25 GB、6～7 天，快 1.5 倍，共 7,719 道';
    expect(whole(text)).toEqual(['2 GB', '188 个', '21–25 GB', '6～7 天', '1.5 倍', '7,719 道']);
    expect(amounts(text).map((one) => one.text).join('')).toBe(text);
    // 量词照全应用那一份（shared 的 MEASURES），两个字的单位整个算
    expect(whole('现在 8 处全中，70 题对 54 题，烧到 92 度，等 5 分钟，花 3 美元，0.4 版本的第 3 步')).toEqual(
      ['8 处', '70 题', '54 题', '92 度', '5 分钟', '3 美元', '0.4 版本', '第 3 步'],
    );
  });

  it('型号、日期里的数，后面不是单位的不算（防：一长串都不许折，行尾空出一大截）', () => {
    for (const text of ['Nimbus Q4-35B 版', 'RTX 5090 显卡', 'v1.2 和旧版', '2026-12-28 存的', '35GB 左右', '分数是 73.62']) expect(whole(text), text).toEqual([]);
  });

  it('在一句话末尾的，从数字算起和标点、叶子一起不折行', () => {
    expect(['这一档要 35 GiB', '一共测了 188 个', '先看 35 GiB 那档'].map(lastWord)).toEqual([6, 5, 2]);
    expect(runs('这一档要 35 GiB[^s1]。')[0]).toMatchObject({ body: [{ text: '这一档要 ' }], tail: [{ text: '35 GiB' }, { text: '。' }] });
  });
});

describe('直接写在句子里的网址', () => {
  it('能点；到汉字、中文标点、右括号为止，末尾的英文句号不算', () => {
    const urls = (text: string) => pieces(text).flatMap((one) => (one.url ? [one.url] : []));
    expect(urls('看https://example.org/x有教程')).toEqual(['https://example.org/x']);
    expect(urls('看 https://example.org/docs/start 有教程')).toEqual(['https://example.org/docs/start']);
    expect(urls('在 https://example.org/a，和（https://example.org/b）里')).toEqual(['https://example.org/a', 'https://example.org/b']);
    expect(pieces('见 https://example.org/a.')).toEqual([
      { style: 'text', text: '见 ' },
      { style: 'link', text: 'example.org/a', url: 'https://example.org/a' },
      { style: 'text', text: '.' },
    ]);
  });

  it('页上不带开头的 https://、www. 和末尾的斜杠，点开的还是原来那个（防：长网址占掉两行，前十个字都没用）', () => {
    expect(pieces('https://www.example.org/docs/')).toEqual([{ style: 'link', text: 'example.org/docs', url: 'https://www.example.org/docs/' }]);
    expect(pieces('https://example.org/go?to=https://example.org')).toMatchObject([{ text: 'example.org/go?to=https://example.org' }]);
  });

  it('网址后面的出处记号照常归这句话，长网址不整条绑在记号上', () => {
    const [only] = runs('教程在 https://example.org/docs/start[^s1]。');
    expect(only).toMatchObject({ claims: ['s1'] });
    expect(only!.tail).toEqual([{ style: 'text', text: '。' }]);
    expect(only!.body.at(-1)).toMatchObject({ style: 'link' });
  });
});
