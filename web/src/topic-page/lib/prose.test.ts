import { describe, expect, it } from 'vitest';
import { cited, pieces, readBlock } from './prose';

const words = (run: { body: readonly { text: string }[]; tail: readonly { text: string }[] }) => [...run.body, ...run.tail].map((one) => one.text).join('');

describe('主题页的一段正文', () => {
  it('段首加黑的半句单拿出来，记号归它前面那一句，排在标点后面', () => {
    const block = readBlock('**先磨细。** 水流得太快，只剩酸[^s1]。一次只拧一格[^s2][^s3]，再尝一杯。');
    expect(block).toMatchObject({ kind: 'p', lead: '先磨细。' });
    const [first, second, rest] = block.lines[0]!;
    expect(first).toMatchObject({ claims: ['s1'] });
    expect(words(first!)).toBe('水流得太快，只剩酸。');
    expect(second).toMatchObject({ claims: ['s2', 's3'] });
    expect(rest).toMatchObject({ claims: null });
    expect(cited(block)).toEqual(['s1', 's2', 's3']);
  });

  it('最后一个字和标点跟记号绑在一起（防：记号单独掉到下一行）', () => {
    const [only] = readBlock('磨细一点[^s1]。').lines[0]!;
    expect(only!.tail.map((one) => one.text).join('')).toBe('点。');
    expect(only!.body.map((one) => one.text).join('')).toBe('磨细一');
  });

  it('提示词那样的引用框、一条一条的清单', () => {
    expect(readBlock('> 你是咖啡师\n> 只问一个问题').lines).toHaveLength(2);
    expect(readBlock('> 你是咖啡师').kind).toBe('quote');
    expect(readBlock('- 先磨细[^s1]\n- 再提水温[^s2]')).toMatchObject({ kind: 'list' });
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
