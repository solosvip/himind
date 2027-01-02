// 一起整理时摆出来的一屏、写成的那几页（fakeKeep.ts 用）。全是编的：不管点的是哪一条，都当它讲手冲。
import type { Category } from '../categoryProtocol';
import type { FormBlock, FormChosen, FormPicks } from '../assistantForm';
import type { WireItem } from '../protocol';
import { keepTurn } from './fakeKnowledgeChange';
import { topicNamed } from './fakeKnowledgeNames';

/** 他回了一句，助手怎么接：接着聊，或者写那一页 */
export interface KeepTurn {
  answer: string;
  /** 他可能会回的几句 */
  replies?: string[];
  /** 写好了的那一页：done 是放上树，undo 是整回撤掉 */
  page?: { id: string; title: string; done(): void; undo(): void };
}

export interface KeepScript {
  /** 不摆一屏，当面聊：头一句后面给的几句，他回一句以后怎么接 */
  talk?: { replies: string[]; reply(said: string): KeepTurn };
  /** 正在读的那一条叫什么 */
  title: string;
  /** 这是什么内容 */
  told: string;
  /** 找到几条 */
  found: string;
  blocks: FormBlock[];
  send?: string;
  rest?: string;
  /** 照他点的、写的写几页：done 是写好了放上树，undo 是整回撤掉。点了「不用写」的一页都没有 */
  write(picks: FormPicks, text: string, chosen: readonly FormChosen[]): { pages: { id: string; title: string }[]; answer: string; done(): void; undo(): void };
}

const WHAT = '一份完整的做法：手冲发酸时先调哪一样。作者拿十二杯对着喝，只改水温和粗细。';
const REASONS = ['写作参考', '照着做', '好工具', '长知识', '选题灵感', '好看', '有共鸣'];
/** 哪一件写成哪一种、写到哪一页 */
const USES = {
  fix: { page: '手冲发酸怎么调', makes: '做法' },
  buy: { page: '水温多少合适', makes: '对比' },
} as const;
type Use = keyof typeof USES;
const titleOf = (item: WireItem) => item.lead.replace(/\s+/g, ' ').slice(0, 24);

/** 照记下的样子写：这是什么、给了哪几样、他写的、没点的、没写进来的 */
const turnOf = (item: WireItem, use: Use, text: string, picked: readonly FormChosen[], passed: string[]) => ({
  turn: `k${String(item.id).padStart(9, '0')}${use[0]}`, at: new Date().toISOString(), item: `${item.source}/${item.source_id ?? item.id}`,
      title: titleOf(item),
  what: WHAT, makes: USES[use].makes, picked: [...picked], ...(text && { said: text }), passed, left: [{ title: '豆子记录员：手冲入门三步', why: '没有新内容' }],
});

export function scriptOf(chosen: readonly WireItem[], topic: string | undefined, categories: readonly Category[]): KeepScript {
  const item = chosen[0]!, ref = (key: string, title: string, author: string) => ({ key, kind: 'item' as const, id: item.id, title, author, source: 'x' });
  const shelf = ({ id, name }: Category) => ({ id: String(id), text: name, on: true }), mine = categories.filter((one) => item.categories?.includes(one.id));
  const spare = categories.filter((one) => !one.parent && !mine.includes(one)).map((one) => ({ ...shelf(one), on: false }));
  const choices = [
    { id: 'fix', text: '早上那杯又酸又涩时，把它调回来', makes: '做法', note: '先动哪一样、一次动多少、尝到什么算对', suggested: true, alone: null },
    { id: 'buy', text: '买壶以前，想清楚要不要能定温的', makes: '对比', note: '几种水温冲出来差多少，不定温的壶怎么凑合', suggested: false, alone: null },
    { id: 'none', text: '不用写', makes: null, note: '只改上面的收藏原因和分类', suggested: false, alone: '不写' },
  ];
  return {
    title: titleOf(item),
    told: WHAT,
    found: '3 条',
    blocks: [
      {
        kind: 'labels', id: 'why', title: '为什么收', note: '前天刚存过一条讲磨豆机的，多半是最近冲得不顺手。', others: [],
        labels: REASONS.map((text, n) => ({ id: String(n + 1), text, on: text === '照着做' })),
      },
      { kind: 'labels', id: 'kind', title: '分类', note: null, labels: mine.length ? mine.map(shelf) : spare.slice(0, 1).map((one) => ({ ...one, on: true })),
          others: mine.length ? spare : spare.slice(1) },
      { kind: 'choices', id: 'use', title: '以后做什么事用得上它', choices },
      {
        kind: 'items', id: 'with', title: '从收藏里补上的', items: [
          { id: 'a', ref: ref('x/a', '浅烘豆子酸不是你的问题', '周末烘豆'), relation: 'adds', note: '豆子烘得浅，本来就带点酸', on: true, when: ['fix'] },
          { id: 'b', ref: ref('x/b', '水开了直接冲就行', '一间小咖啡'), relation: 'against', note: '他说不用放凉，和这条的 94 度对不上', on: true, when: ['fix', 'buy'] },
          { id: 'c', ref: ref('x/c', '手冲入门三步', '豆子记录员'), relation: 'same', note: '没有新内容', on: false, when: ['fix'] },
        ],
      },
      { kind: 'gaps', id: 'gaps', title: '收藏里还缺的', gaps: [{ text: '同一包豆子放了一个月以后，怎么跟着调', when: ['fix'] }, { text: '能定温的壶，贵的和便宜的差在哪', when: ['buy'] }] },
      {
        kind: 'pages', id: 'page', title: '写到知识树上', pages: [
          { id: 'fix', title: USES.fix.page, note: '做法，新的一页，咖啡', when: ['fix'] },
          { id: 'buy', title: USES.buy.page, note: '对比，已有 2 条收藏', when: ['buy'] },
        ],
      },
    ],
    ...(topic && { send: '补进这一页' }),
    write(picks, text, picked) {
      const own = picks.use ?? [], uses = (own.length ? own : ['fix']).filter((one): one is Use => one in USES),
          passed = choices.filter(({ id }) => own.length > 0 && id !== 'none' && !own.includes(id));
      const pages = uses.map((use) => ({ use, id: topicNamed(USES[use].page).id, title: topicNamed(USES[use].page).name }));
      let backs: (() => void)[] = [];
      return {
        pages,
        answer: pages.length ? '写好了：三件事，一处说法相反。' : '没有写进知识库，收藏原因和分类已改好。',
        done: () => void (backs = pages.map(({ use, id }) => keepTurn(id, turnOf(item, use, text, picked, passed.map((one) => one.text))))),
        undo: () => backs.forEach((back) => back()),
      };
    },
  };
}
