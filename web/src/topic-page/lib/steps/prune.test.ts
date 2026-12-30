// 按存入顺序看：一段里还没来的字先拿掉，剩下的照样读得通。
import { describe, expect, test } from 'vitest';
import { readBlocks, type Block, type Shape } from '../blocks';
import type { Piece, Run } from '../prose';
import { pruner, type Come } from './prune';

const text = (pieces: readonly Piece[]) => pieces.map((one) => one.text).join('');
const words = (line: readonly Run[]) => line.map((run) => text([...run.body, ...run.tail])).join('');
/** 一块里从上到下的字 */
function said(block: Block): string[] {
  switch (block.kind) {
    case 'grid':
      return block.cells.map((cell) => cell.big);
    case 'pairs':
    case 'myths':
      return block.rows.map((row) => `${row.name}：${words(row.line)}`);
    case 'choices':
      return block.rows.map((row) => [row.when.flat(), row.pick, row.cost].map(text).join(' '));
    case 'table':
      return block.rows.map((row) => row.cells.map(text).join(' '));
    case 'clash':
      return [`${block.title}（${block.tag}）`, ...block.sides.map((side) => side.big), ...block.reads.map(words)];
    case 'rows':
      return block.rows.map((row) => words(row.line));
    default:
      return [block.code ?? words(block.lead), ...block.lines.map(words)].filter(Boolean);
  }
}

/** gone 里的几句还没来；x 开头的页上已经没有这一句了 */
function left(md: string, gone: readonly string[], more: Partial<Come> & { by?: 'ai' | 'user'; shape?: Shape } = {}) {
  const { by = 'ai', shape = null, argued = new Set<string>(), later = [] } = more;
  const here = (id: string) => (id.startsWith('x') ? undefined : !gone.includes(id));
  return pruner({ here, argued, later })(readBlocks(md, shape), by).map(said);
}

describe('一句话等它挂着的几句说法都来了才出现', () => {
  test('后半句还没来，停在逗号上的换成句号；都来了一个字不改（防：一句话说到一半，末尾挂着逗号）', () => {
    const md = '先磨细[^s1]，再降两度[^s2][^s3]。';
    expect(left(md, ['s2'])).toEqual([['先磨细。']]);
    expect(left(md, ['s1'])).toEqual([['再降两度。']]);
    expect(left(md, [])).toEqual([['先磨细，再降两度。']]);
    expect(left(md, ['s1', 's2'])).toEqual([]);
  });

  test('停在加黑的词、英文上的也收得住', () => {
    expect(left('先用 **小号滤杯**[^s1]，再换大的[^s2]。', ['s2'])).toEqual([['先用 小号滤杯。']]);
    expect(left('Grind finer[^s1], then cool the water[^s2].', ['s2'])).toEqual([['Grind finer.']]);
  });

  test('没挂说法的字，等这一块挂着的都到齐（防：下结论的那半句比它的依据先出来）', () => {
    const md = '**水温先降两度。** 深烘容易苦[^s1]，再不行就磨粗[^s2]。别的不用动。';
    expect(left(md, ['s2'])).toEqual([['深烘容易苦。']]);
    expect(left(md, [])).toEqual([['水温先降两度。', '深烘容易苦，再不行就磨粗。别的不用动。']]);
  });

  test('挂着的那一句页上已经没有了，当作没挂（防：那句话到最后一步也不出来）', () => {
    expect(left('先磨细[^x1]。再降两度[^s1]。', [])).toEqual([['先磨细。再降两度。']]);
    expect(left('先磨细[^x1]。再降两度[^s1]。', ['s1'])).toEqual([]);
  });
});

describe('一处都没挂说法的一整块', () => {
  test('跟着后面那块来，后面没有就跟着前面那块（防：「照着这个格式记：」孤零零一行，下面什么都没有）', () => {
    const md = '照着这几条记：\n\n- 豆子多少[^s1]\n- 水温多少[^s2]\n\n记三回就够。';
    expect(left(md, ['s1', 's2'])).toEqual([]);
    expect(left(md, ['s2'])).toEqual([['照着这几条记：'], ['豆子多少'], ['记三回就够。']]);
  });

  test('用户自己写的一直在；AI 写的、整段都没挂的到最后才出来（防：分步看时用户记的那一笔不见了）', () => {
    expect(left('自己记一笔。', [], { by: 'user' })).toEqual([['自己记一笔。']]);
    expect(left('别的不用动。', [])).toEqual([]);
  });

  test('能复制的一段缺一截就没法用，到齐才出来', () => {
    const md = '```\n磨细\n降温\n```[^s1][^s2]';
    expect(left(md, ['s2'])).toEqual([]);
    expect(left(md, [])[0]![0]).toBe('磨细\n降温');
  });
});

describe('几格、两栏、表：来一样多一样', () => {
  test('没来的那一格、那一行不留空位（防：空着一格，或者还没来的数先露出来）', () => {
    expect(left('- **15 克**｜豆子[^s1]\n- **92 度**｜水温[^s2]\n- **3 分钟**｜一共', ['s2'])).toEqual([['15 克']]);
    expect(left('- **浅烘**：水烫一点[^s1]，磨细[^s2]\n- **深烘**：低两度[^s3]', ['s2'])).toEqual([['浅烘：水烫一点。', '深烘：低两度']]);
  });

  test('表里自己没写出处的一行照表头的出处；写了的照自己的（防：出处写在表头里的表，第一步是空的，或者全露出来）', () => {
    const table = (head: string) => `| 滤杯 | 一次最多${head} |\n| --- | --- |\n| 小号 | 15 克 |\n| 大号[^s2] | 30 克 |`;
    expect(left(table('[^s1]'), ['s2'])).toEqual([['小号 15 克']]);
    expect(left(table('[^s1]'), ['s1'])).toEqual([['大号 30 克']]);
    expect(left(table(''), ['s2'])).toEqual([]);
  });
});

describe('开头写了结论的一页', () => {
  test('段首加黑的那句讲的是整段，整段到齐才出来（防：分步看到第一步，就先露出最后的结论）', () => {
    const md = '**先磨细，再提水温**\n\n- **发酸**：磨细一点[^s1]\n- **还酸**：提到 92 度[^s2]';
    expect(left(md, ['s2'], { shape: 'rows' })).toEqual([['发酸：磨细一点']]);
    expect(left(md, [], { shape: 'rows' })).toEqual([['先磨细，再提水温'], ['发酸：磨细一点', '还酸：提到 92 度']]);
  });

  test('一条结论等撑着它的几句都来了；一条误解等说错的那句来了（防：还没人这么说过，就先写它错了）', () => {
    const table = '| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 一个人 | 小号[^s1][^s2] | 冲两回 |\n| 两个人 | 中号[^s1] | 偏大 |';
    expect(left(table, ['s2'])).toEqual([['两个人 中号 偏大']]);
    const myths = '- **不用冲滤纸**[^s1]：冲了才没有纸味\n- **越烫越香**：92 度就够[^s2]\n- **越细越好**[^s3]：太细会苦[^s2]';
    expect(left(myths, ['s2', 's3'], { shape: 'myths' })).toEqual([['不用冲滤纸：冲了才没有纸味']]);
    expect(left(myths, ['s1', 's3'], { shape: 'myths' })).toEqual([['越烫越香：92 度就够']]);
  });
});

describe('有争议的一件', () => {
  const md = '**水要多烫**（看豆子）[^s1]\n\n- **刚烧开**｜甲[^s1]\n- **九十六度**｜冲煮手册\n- **八十八度**｜咖啡论坛\n\n浅烘用烫的[^s2]。';
  const argued = new Set(['s1']);

  test('几方到齐了才写结论；没到齐的先写「没有定论」，下面的看法也不出来（防：第三方还没查，就先写了听谁的）', () => {
    expect(left(md, [], { argued })).toEqual([['水要多烫（看豆子）', '刚烧开', '九十六度', '八十八度', '浅烘用烫的。']]);
    expect(left(md, ['s2'], { argued })).toEqual([['水要多烫（看豆子）', '刚烧开', '九十六度', '八十八度']]);
    expect(left(md, [], { argued, later: ['咖啡论坛'] })).toEqual([['水要多烫（没有定论）', '刚烧开', '九十六度']]);
  });

  test('不到两方、还没有第二个人说过的，这一件先不出来（防：一个人的话摆成一场争论）', () => {
    expect(left(md, [], { argued, later: ['咖啡论坛', '冲煮手册'] })).toEqual([]);
    expect(left(md, [])).toEqual([]);
    expect(left(md, ['s1'], { argued })).toEqual([]);
  });

  test('太短的名字不拿来认是哪一方（防：作者叫「水」，带「水」字的几方全不见了）', () => {
    expect(left(md, [], { argued, later: ['坛'] })[0]).toHaveLength(5);
  });
});
