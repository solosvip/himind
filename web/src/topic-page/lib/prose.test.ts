import { describe, expect, it } from 'vitest';
import { cited, pieces, readBlocks } from './prose';

const readBlock = (text: string) => readBlocks(text)[0]!;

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

  it('号照后台起的写，字母和数字混着，一样认得出（防：记号原样印在正文里）', () => {
    const block = readBlock('水温先定在 92 度[^sfmx4deyrcr]，再一度一度往上试[^s2h0k9wq31][^s7xvb8n4qte]。');
    expect(cited(block)).toEqual(['sfmx4deyrcr', 's2h0k9wq31', 's7xvb8n4qte']);
    expect(block.lines[0]!.map(words).join('')).toBe('水温先定在 92 度，再一度一度往上试。');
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

describe('一个方面里的几块（后台只存成一段字）', () => {
  it('空一行分段，步骤、清单、引用各认各的（防：全接成一大段）', () => {
    const blocks = readBlocks('**先做通一个。** 照教程来[^s1]。\n\n做好了先试[^s2]。\n\n3. 打开设置\n4. 打开远程登录\n- 一条\n> 一句原话');
    expect(blocks.map((one) => one.kind)).toEqual(['p', 'p', 'steps', 'list', 'quote']);
    expect(blocks.map((one) => one.lead)).toEqual(['先做通一个。', '', '', '', '']);
    expect(blocks[2]).toMatchObject({ start: 3 });
    expect(blocks[1]).toMatchObject({ kind: 'p', lead: '' });
    expect(blocks[2]!.lines).toHaveLength(2);
    expect(blocks.flatMap(cited)).toEqual(['s1', 's2']);
  });

  it('清单里缩进换的行接在上一条', () => {
    const [list] = readBlocks('- 先磨细\n  再提水温');
    expect(list!.lines).toHaveLength(1);
    expect(list!.lines[0]![0]!.body).toEqual([{ style: 'text', text: '先磨细再提水温' }]);
  });

  it('三个反引号之间照原样换行，里外的出处记号拿出来（防：记号当代码显示）', () => {
    const [code, mark, after] = readBlocks('```\nnpm install\nnpx demo[^s1]\n```[^s2]\n然后打开页面');
    expect(code).toMatchObject({ kind: 'code', code: 'npm install\nnpx demo' });
    expect(cited(code!)).toEqual(['s1']);
    expect(cited(mark!)).toEqual(['s2']);
    expect(after!.kind).toBe('p');
  });
});

describe('换了行的接起来', () => {
  it('英文、数字两边补空格，中文直接接（防：两个英文词粘成一个）', () => {
    const said = (text: string) => readBlocks(text)[0]!.lines[0]![0]!.body.map((one) => one.text).join('');
    expect(said('open the\nterminal, then\n2 lines')).toBe('open the terminal, then 2 lines');
    expect(said('先磨细\n再提水温')).toBe('先磨细再提水温');
    expect(said('装好 Node\n之后再试')).toBe('装好 Node之后再试');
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
    const [only] = readBlocks('教程在 https://example.org/docs/start[^s1]。')[0]!.lines[0]!;
    expect(only).toMatchObject({ claims: ['s1'] });
    expect(only!.tail).toEqual([{ style: 'text', text: '。' }]);
    expect(only!.body.at(-1)).toMatchObject({ style: 'link' });
  });
});
