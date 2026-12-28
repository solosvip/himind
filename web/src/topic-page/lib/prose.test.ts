import { describe, expect, it } from 'vitest';
import { pieces, runs } from './prose';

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

describe('直接写在句子里的网址', () => {
  it('能点；到汉字、中文标点、右括号为止，末尾的英文句号不算', () => {
    const urls = (text: string) => pieces(text).flatMap((one) => (one.url ? [one.url] : []));
    expect(urls('看https://example.org/x有教程')).toEqual(['https://example.org/x']);
    expect(urls('看 https://example.org/docs/start 有教程')).toEqual(['https://example.org/docs/start']);
    expect(urls('在 https://example.org/a，和（https://example.org/b）里')).toEqual(['https://example.org/a', 'https://example.org/b']);
    expect(pieces('见 https://example.org/a.')).toEqual([
      { style: 'text', text: '见 ' },
      { style: 'link', text: 'https://example.org/a', url: 'https://example.org/a' },
      { style: 'text', text: '.' },
    ]);
  });

  it('网址后面的出处记号照常归这句话，长网址不整条绑在记号上', () => {
    const [only] = runs('教程在 https://example.org/docs/start[^s1]。');
    expect(only).toMatchObject({ claims: ['s1'] });
    expect(only!.tail).toEqual([{ style: 'text', text: '。' }]);
    expect(only!.body.at(-1)).toMatchObject({ style: 'link' });
  });
});
