// 假外框主题页的「相关资源」：条目都是假条目列表里真有的（点得开），字另编，长的短的都有。
// 页面地址带 ?kbuses=none 一个都没有；?kbuses=one 只有一样工具。
import { entryAt } from './fakeLibrary';
import { DIRECTIONS } from './fakeLibraryWords';

const SHORT = '〔做成什么样〕，只要〔多久〕。\n〔一张表：一行一种情况〕\n今天就先〔一个动作〕。';
const LONG = [
  '〔读者最怕的那件事〕，多半不是〔大家以为的原因〕。',
  '',
  '我试了〔多久〕，只改了〔一样东西〕，结果是〔变成什么样〕。',
  '',
  '先说做法，再说为什么：',
  '1. 〔第一步，一句话说完〕',
  '2. 〔第二步，写清楚做到什么程度算好〕',
  '3. 〔第三步〕',
  '',
  '为什么管用：〔一句原理，不用术语〕。',
  '',
  '什么时候不管用：',
  '- 〔一种情况〕，这时候换成〔另一个做法〕',
  '- 〔另一种情况〕，先别动，等〔多久〕再看',
  '',
  '手边没有〔需要的东西〕的，拿〔替代品〕顶上，差别在〔哪里〕。',
  '',
  '今天先做第一步，明天这个时候看〔看哪里〕有没有变化。',
].join('\n');

type Use = (typeof DIRECTIONS)[number]['use'];
interface Script {
  /** 假列表里这个方向的第几条 */
  nth: number;
  summary: string;
  take?: { text: string } | { url: string };
}

const SCRIPTS: readonly [Use, readonly Script[]][] = [
  ['read', [
    { nth: 0, summary: '开头给结论，中间只放一张表，结尾只留一个动作。表里的数都来自自己试过的那几回，读的人照着抄就能用。', take: { text: SHORT } },
    { nth: 3, summary: '第一句先写读者最怕的那件事，紧接着说多半不是他以为的那个原因；后面三步每步一句话，最后写清楚什么时候不管用，读的人不会白试。', take: { text: LONG } },
  ]],
  ['open', [
    { nth: 0, summary: '边冲边记时间和水量，自动存成一条记录。', take: { url: 'https://example.com/tool-0' } },
    { nth: 3, summary: '填上几个人喝、想要多浓，算出要多少豆子、多少水；换一包豆子也能照着旧的比例重新算一遍，不用每回拿纸笔再除一次。', take: { url: 'https://example.com/tool-3' } },
    { nth: 7, summary: '开封那天记一笔，快过味了提醒一声。' },
    { nth: 6, summary: '拍一张豆子的照片，看它烘得多深。', take: { url: 'https://example.com/tool-6' } },
    { nth: 1, summary: '到点提醒换滤芯。', take: { url: 'https://example.com/tool-1' } },
  ]],
  ['pick', [
    { nth: 0, summary: '两分半就滴完，剩下的时间都花在找东西上。别人讲怎么冲得好，这篇讲怎么冲得快。' },
    { nth: 4, summary: '同一包豆子放三个地方，隔两周各冲一杯。' },
  ]],
];

export function usesOf() {
  const asked = new URLSearchParams(globalThis.location?.search ?? '').get('kbuses');
  if (asked === 'none') return [];
  return SCRIPTS.filter(([use]) => asked !== 'one' || use === 'open').map(([use, scripts]) => {
    const direction = DIRECTIONS.find((one) => one.use === use)!;
    const rows = scripts
      .slice(0, asked === 'one' ? 1 : undefined)
      .map(({ nth, summary, take }) => ({ ...entryAt(direction, nth), summary, ...(take ? { take } : {}) }));
    return { direction: { id: direction.id, name: direction.name, icon: direction.icon }, use, rows };
  });
}
