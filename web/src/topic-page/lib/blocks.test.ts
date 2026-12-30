import { describe, expect, it } from 'vitest';
import { cited, readBlocks, type Block, type Plain } from './blocks';
import type { Line, Piece } from './prose';

const text = (pieces: readonly Piece[]) => pieces.map((one) => one.text).join('');
const words = (line: Line) => line.map((run) => text([...run.body, ...run.tail])).join('');
const plain = (block: Block | undefined) => block as Plain;

describe('一个方面里的几块（后台只存成一段字）', () => {
  it('空一行分段，步骤、清单、引用各认各的（防：全接成一大段）', () => {
    const blocks = readBlocks('**先做通一个。** 照教程来[^s1]。\n\n做好了先试[^s2]。\n\n3. 打开设置\n4. 打开远程登录\n- 一条\n> 一句原话');
    expect(blocks.map((one) => one.kind)).toEqual(['p', 'p', 'steps', 'list', 'quote']);
    expect(blocks.map((one) => words(plain(one).lead))).toEqual(['先做通一个。', '', '', '', '']);
    expect(blocks[2]).toMatchObject({ start: 3 });
    expect(plain(blocks[2]).lines).toHaveLength(2);
    expect(blocks.flatMap(cited)).toEqual(['s1', 's2']);
  });

  it('段首加黑的半句后面紧跟着记号：记号归这半句，不归后面的话（防：点结论，摆出来的是别的句子的依据）', () => {
    const block = plain(readBlocks('**先磨细[^s1]。** 水流得太快。')[0]);
    expect(block.lead[0]).toMatchObject({ claims: ['s1'] });
    const after = plain(readBlocks('**先磨细。**[^s1] 水流得太快[^s2]。')[0]);
    expect(after.lead[0]).toMatchObject({ claims: ['s1'] });
    expect(after.lines[0]![0]).toMatchObject({ claims: ['s2'] });
    expect(cited(after)).toEqual(['s1', 's2']);
  });

  it('写了结论的一页，步骤后面紧跟着的几行一件事照样排成两栏；老的页还是一串清单（防：一节里别的行都分左右，就这两行前面是个黑点）', () => {
    const text = '1. 先冲湿\n2. 再放粉[^s1]\n\n- **水温**：九十二度[^s2]\n- **时间**：两分半[^s3]';
    const [steps, rows] = readBlocks(text, 'rows');
    expect(plain(steps)).toMatchObject({ kind: 'steps', start: 1 });
    expect(rows).toMatchObject({ kind: 'pairs', rows: [{ name: '水温' }, { name: '时间' }] });
    expect(readBlocks(text).map((one) => one.kind)).toEqual(['steps', 'list']);
  });

  it('清单里缩进换的行接在上一条', () => {
    const [list] = readBlocks('- 先磨细\n  再提水温');
    expect(plain(list).lines.map(words)).toEqual(['先磨细再提水温']);
  });

  it('三个反引号之间照原样换行，里外的出处记号都归它（防：记号当代码显示、复制走带着记号、叶子单独掉到下一行）', () => {
    const [code, after, ...rest] = readBlocks('```\nnpm install\nnpx demo[^s1]\n```[^s2]\n然后打开页面');
    expect(code).toMatchObject({ kind: 'code', code: 'npm install\nnpx demo' });
    expect(cited(code!)).toEqual(['s1', 's2']);
    expect([after!.kind, rest]).toEqual(['p', []]);
  });

  it('换了行的接起来：英文、数字两边补空格，中文直接接（防：两个英文词粘成一个）', () => {
    const said = (from: string) => words(plain(readBlocks(from)[0]).lines[0]!);
    expect(said('open the\nterminal, then\n2 lines')).toBe('open the terminal, then 2 lines');
    expect(said('先磨细\n再提水温')).toBe('先磨细再提水温');
    expect(said('装好 Node\n之后再试')).toBe('装好 Node之后再试');
  });
});

describe('跟在表后面的', () => {
  const TABLE = '| 滤杯 | 一次最多 |\n| --- | --- |\n| 小号[^s1] | 15 克 |';
  const kinds = (after: string) => readBlocks(`${TABLE}\n\n${after}`).map((one) => one.kind);

  it('没写出处的一段是给表做的说明；有出处的、加黑开头的、再后面的都是正文', () => {
    expect(kinds('横条是一次最多放多少。')).toEqual(['table', 'note']);
    expect(kinds('一个人喝买小号[^s2]。')).toEqual(['table', 'p']);
    expect(kinds('**买小号。** 别的先不用看。')).toEqual(['table', 'p']);
    expect(kinds('横条是一次最多放多少。\n\n先买一个试试。')).toEqual(['table', 'note', 'p']);
  });

  it('最后一句冒号收尾、引出下面名单的，那一句照正文排（防：名单上头一行小灰字，读着像在说上面的表）', () => {
    const [, note, lead, list] = readBlocks(`${TABLE}\n\n三档能放在一起比。还有两种没测过：\n\n- 陶瓷的\n- 树脂的`);
    expect([note, lead].map((one) => [one!.kind, plain(one!).lines.map(words)])).toEqual([['note', ['三档能放在一起比。']], ['p', ['还有两种没测过：']]]);
    expect(list!.kind).toBe('list');
    expect(kinds('还有两种没测过：\n\n- 陶瓷的')).toEqual(['table', 'p', 'list']);
  });

  it('单独的一串记号管整张表，不自己占一行（防：表底下孤零零几片叶子）', () => {
    const [table, ...rest] = readBlocks(`${TABLE}\n\n[^s2][^s3]`);
    expect(rest).toEqual([]);
    expect(table).toMatchObject({ kind: 'table', claims: ['s2', 's3'] });
    expect(cited(table!)).toEqual(['s2', 's3', 's1']);
  });
});

describe('几格和两栏清单', () => {
  it('每一项都是「加黑的短词 ｜ 说明」的排成几格，记号归那一格', () => {
    const [grid] = readBlocks('- **15 克**｜一次的豆子[^s1]\n- **92 度**｜浅烘的水温｜深烘低两度[^s2][^s3]');
    expect(grid).toMatchObject({ kind: 'grid', cells: [{ big: '15 克', claims: ['s1'] }, { big: '92 度', claims: ['s2', 's3'] }] });
    expect(grid!.kind === 'grid' && grid!.cells[1]!.says.map(text)).toEqual(['浅烘的水温', '深烘低两度']);
    expect(cited(grid!)).toEqual(['s1', 's2', 's3']);
  });

  it('有一项不是这种写法、大字太长：照普通的清单排（防：一格挤成一长条）', () => {
    expect(readBlocks('- **15 克**｜一次的豆子\n- 别的话')[0]!.kind).toBe('list');
    expect(readBlocks('- **一次要用十五克左右的豆子才够**｜说明')[0]!.kind).toBe('list');
  });

  it('每一项都是「加黑的名字：一句话」的排成两栏；只有一项的不排', () => {
    const [pairs] = readBlocks('- **磨豆**：先磨细一格[^s1]\n- **水温：** 再提两度[^s2]');
    expect(pairs).toMatchObject({ kind: 'pairs', rows: [{ name: '磨豆' }, { name: '水温' }] });
    expect(cited(pairs!)).toEqual(['s1', 's2']);
    expect(readBlocks('- **磨豆**：先磨细一格')[0]!.kind).toBe('list');
  });
});

describe('有争议的一件', () => {
  const ONE = '**水要多烫**（没有定论）[^s1]\n\n- **刚烧开**｜豆子记录员｜12月1日[^s2]\n- **九十六度**｜一间小咖啡\n\n浅烘可以更烫[^s3]。\n\n先从九十二度试起。';

  it('题目、标签、几方、怎么看都认得出，后面两段都归它', () => {
    const [clash, ...rest] = readBlocks(ONE);
    expect(rest).toEqual([]);
    expect(clash).toMatchObject({ kind: 'clash', title: '水要多烫', tag: '没有定论', claims: ['s1'] });
    expect(clash!.kind === 'clash' && [clash!.sides.length, clash!.reads.map(words)]).toEqual([2, ['浅烘可以更烫。', '先从九十二度试起。']]);
    expect(cited(clash!)).toEqual(['s1', 's2', 's3']);
  });

  it('挨着的两件各是各的（防：第二件的题目并进第一件的说明里）', () => {
    const blocks = readBlocks(`${ONE}\n\n**闷多久**（测法不同）\n\n- **半分钟**｜说明书\n- **一分钟**｜一条收藏`);
    expect(blocks.map((one) => one.kind === 'clash' && one.title)).toEqual(['水要多烫', '闷多久']);
  });

  it('加黑带括号、后面不是几格的，就是普通的一段', () => {
    expect(readBlocks('**水要多烫**（没有定论）\n\n说法不一样。').map((one) => one.kind)).toEqual(['p', 'p']);
  });
});
