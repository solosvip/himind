// 假外框的另一副主题页内容：正文里几样东西齐全的一页（要点、表、榜、两栏清单、能复制的一段、有争议的几件），写法照说明书教 AI 的那样。
// 页面地址带 ?kbpage=whole 才用它（fakeKnowledgeTopic.ts）；写的是选手冲滤杯，全是编的。
import type { PageScript } from './fakeKnowledgeTopic';

export const SAID: PageScript['said'] = [
  {
    id: 'sw5h2ka0001', facet: 1, kind: '做法', text: '一个人喝，小号滤杯就够', mark: 'confirmed', why: '两条收藏都这么说，说明书上写的量也对得上',
    by: [[0, '一个人喝买小号，大的反而冲不匀'], [2, '自己喝用小号']],
    checked: [['https://example.org/dripper/guide', '小号一次一到两杯', 'origin', '滤杯说明书']],
  },
  {
    id: 'sw5h2ka0002', facet: 1, kind: '数据', text: '小号滤杯一次最多出 240 毫升', mark: 'confirmed', why: '说明书上写着；另有两个人量过，差不到 10 毫升',
    by: [[0, '小号冲满就是 240'], [2, '小号 240 毫升封顶'], [1, '小的那只最多 240']],
    checked: [
      ['https://example.org/dripper/guide', '小号：240 毫升', 'origin', '滤杯说明书'],
      ['https://example.org/forum/dripper', '量了三次，235 到 242 毫升', 'third', '咖啡论坛'],
      ['https://example.org/review/dripper', '实测 238 毫升', 'third', '冲煮器具评测'],
    ],
  },
  {
    id: 'sw5h2ka0003', facet: 1, kind: '数据', text: '中号滤杯一次最多出 480 毫升', mark: 'confirmed', why: '说明书上写着',
    by: [[2, '中号 480 毫升']], checked: [['https://example.org/dripper/guide', '中号：480 毫升', 'origin', '滤杯说明书']],
  },
  {
    id: 'sw5h2ka0004', facet: 1, kind: '数据', text: '大号滤杯一次最多出 720 毫升', mark: 'single', why: '只有一条收藏写了这个数，说明书上没有大号',
    by: [[2, '大号能到 720']],
  },
  {
    id: 'sw5h2ka0005', facet: 1, kind: '事实', text: '杯壁上的纹路越深，水走得越快', mark: 'single', why: '只有一条收藏这么说，没找到别的出处',
    by: [[1, '纹路深的那只，同样的磨度快了二十秒']],
  },
  {
    id: 'sw5h2ka0006', facet: 1, kind: '观点', text: '平底滤杯冲出来的味道更匀', mark: 'opinion', why: '这是喜好，不是能查证的事',
    by: [[3, '我更喜欢平底的，喝着匀']],
  },
  {
    id: 'sw5h2ka0007', facet: 2, kind: '做法', text: '发酸先把豆子磨细一点', mark: 'confirmed', why: '三条收藏都这么说，冲煮协会的说明也是这个道理',
    by: [[0, '酸就先磨细一格'], [2, '两分钟就滴完的，磨细一点再来'], [1, '先动磨度，再动水温']],
    checked: [['https://example.org/brewing/extraction', '磨得越细，水带出来的东西越多', 'third', '冲煮协会']],
  },
  {
    id: 'sw5h2ka0008', facet: 2, kind: '做法', text: '发苦把水温降两度', mark: 'single', why: '只有一条收藏这么说',
    by: [[1, '苦了就降两度再试']],
  },
  {
    id: 'sw5h2ka0009', facet: 2, kind: '数据', text: '浅烘的豆子用 92 度的水', mark: 'confirmed', why: '作者拿十二杯对着喝过；冲煮协会写的是九十到九十六度',
    by: [[1, '浅烘我都用九十二度往上']],
    checked: [['https://example.org/brewing/temperature', '常见建议水温在九十到九十六度之间', 'third', '冲煮协会']],
  },
  {
    id: 'sw5h2ka0010', facet: 3, kind: '做法', text: '每冲一杯，把用的几个数写成三行，下一杯只改一个', mark: 'single', why: '只有一条收藏这么做',
    by: [[0, '我的记录就三行：用了多少、怎么冲的、喝着怎么样']],
  },
  {
    id: 'sw5h2ka0011', facet: 4, kind: '数据', text: '十二个人蒙着眼喝，耶加平均 92.1 分，排第一', mark: 'single', why: '分数只出自这一场，喝的人也不多',
    by: [[3, '十二个人盲喝，耶加 92.1，曼特宁 88.4，拼配 81.2，速溶 60.5']],
  },
  {
    id: 'sw5h2ka0012', facet: 2, kind: '做法', text: '刚烧开的水能不能直接冲，说法不一', mark: 'disputed', why: '两条收藏说法相反，说明书没有写',
    by: [[0, '水开了直接冲，别等'], [1, '冲到九十六度就发苦了，烧开放半分钟', true]],
  },
  {
    id: 'sw5h2ka0013', facet: 2, kind: '数据', text: '闷蒸要闷多久，写法不同', mark: 'disputed', why: '一个从倒水算起，一个从滴出第一滴算起',
    by: [[2, '闷一分钟'], [1, '闷半分钟就够', true]],
    checked: [['https://example.org/brewing/bloom', '闷蒸三十到四十秒', 'origin', '冲煮说明书']],
  },
  {
    id: 'sw5h2ka0014', facet: 1, kind: '做法', text: '滤纸不用先拿水冲一遍', mark: 'wrong', why: '说明书写着先冲一遍，不冲喝得出纸味',
    by: [[1, '滤纸直接用就行，冲水是多此一举']], faults: { 1: ['wrong', '说明书第一步就是冲滤纸'] },
    checked: [['https://example.org/dripper/guide', '放好滤纸，先用热水冲一遍', 'origin', '滤杯说明书']],
  },
  {
    id: 'sw5h2ka0015', facet: 1, kind: '事实', text: '小号滤杯配 01 号滤纸，中号配 02 号', mark: 'confirmed', why: '收藏里都没写，说明书上写着',
    by: [], checked: [['https://example.org/dripper/guide', '小号用 01 号滤纸，中号用 02 号', 'origin', '滤杯说明书']],
  },
];

export const TABLE = [
  '| 型号 | 一次最多（横条，满 1000 毫升） | 滴完 | 适合谁 | 重量 | 价钱 |',
  '| --- | --- | --- | --- | --- | --- |',
  '| 小号[^sw5h2ka0002] | 240 毫升 | 2 分钟 | 一个人喝，或者想多试几种豆子 | 120 克 | 60 元 |',
  '| **中号**[^sw5h2ka0003] | 480 毫升 | 3 分钟 | 两个人喝 | 180 克 | 90 元 |',
  '| 大号[^sw5h2ka0004] | 720 毫升 | 4 分钟 | 三四个人，或者冲一壶冰的放着 | 没写 | 130 元 |',
];
export const RANKS = [
  '| 豆子[^sw5h2ka0011] | 平均分（横条，满 100） | |',
  '| --- | --- | --- |',
  '| **耶加** | 92.1 | 浅烘，花香最明显 |',
  '| 曼特宁 | 88.4 | |',
  '| 拼配 | 81.2 | **价钱只有一半** |',
  '| 速溶 | 60.5 | |',
];

export const GAPS = [{ text: '磨豆机没有刻度怎么办', why: '现有收藏用的都是带刻度的磨豆机' }];
export const CLASHES = '**刚烧开的水能不能直接冲**（没有定论）[^sw5h2ka0012]\n\n- **直接冲**｜豆子记录员｜2026-12-01\n- **放半分钟**｜一间小咖啡｜2026-12-09\n- **没有写**｜滤杯说明书\n\n'
  + '浅烘的可以烫一点，深烘的先放半分钟再试。\n\n'
  + '**闷蒸要闷多久**（算法不同）[^sw5h2ka0013]\n\n- **一分钟**｜从倒水算起\n- **半分钟**｜从滴出第一滴算起\n\n两边差的就是水渗下去的那半分钟，照说明书的三四十秒来就行。';

export const WHOLE: PageScript = {
  line: '一个人喝买小号，两个人喝买中号。买回来先调磨度，再调水温；每冲一杯记三行，下一杯只改一个数。',
  facets: ['要点', '滤杯怎么选', '调味道', '怎么记', '豆子排名', '有争议'],
  said: SAID,
  paragraphs: [
    [0, 'ai', '- **240 毫升**｜小号一次最多[^sw5h2ka0002]\n- **92 度**｜浅烘的水温[^sw5h2ka0009]\n- **先磨细 1 到 2 格**｜发酸的时候[^sw5h2ka0007]\n- **三行**｜每冲一杯记这么多[^sw5h2ka0010]'],
    [
      1, 'ai',
      `**一个人喝，买小号就够[^sw5h2ka0001]。** 再大的冲不满，水走得太快，反而容易酸。\n\n${TABLE.join('\n')}\n\n横条是一次能出多少，满格是一升。\n\n`
        + '- **纹路深**：水走得快，豆子要磨细一点[^sw5h2ka0005]\n- **平底**：味道更匀，要多等半分钟[^sw5h2ka0006]\n- **滤纸**：小号配 01 号，中号配 02 号[^sw5h2ka0015]\n- **旧滤杯**：照样能用，换一张厚一点的滤纸就行',
    ],
    [2, 'ai', '**先动磨度，再动水温。** 发酸先把豆子磨细一点[^sw5h2ka0007]，还酸就把水温提到 92 度[^sw5h2ka0009]。发苦反过来，降两度再试[^sw5h2ka0008]。'],
    [
      3, 'ai',
      '照着这个格式记，下一杯只改一个数：\n\n```\n豆子 15 克，水 240 毫升，92 度\n磨到第 14 格，闷 30 秒\n滴完 2 分 20 秒，酸了一点\n```[^sw5h2ka0010]\n\n'
        + '爱用电脑记的，敲这一行：\n\n```\nbrew-log --beans 15 --water 240 --temperature 92 --grind-size 14 '
        + '--bloom-time 30 --timer 140 --save-to december-notes.txt --taste sour\n```',
    ],
    [4, 'ai', `**浅烘的耶加排第一。** 十二个人 2026-12-09 蒙着眼喝，打的分取平均。\n\n${RANKS.join('\n')}`],
    [5, 'ai', CLASHES],
  ],
  gaps: GAPS,
};
