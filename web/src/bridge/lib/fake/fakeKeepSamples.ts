// 一起整理时摆出来的一屏、写成的那一页（fakeKeep.ts 用）。全是编的：不管点的是哪一条，都当它讲手冲。
import type { FormBlock, FormChosen, FormPicks } from '../assistantForm';
import type { WireItem } from '../protocol';
import { keepTurn } from './fakeKnowledgeChange';
import { topicNamed } from './fakeKnowledgeNames';

export interface KeepScript {
  /** 正在读的那一条叫什么 */
  title: string;
  /** 一句话说这条讲什么 */
  told: string;
  /** 找到几条 */
  found: string;
  blocks: FormBlock[];
  send?: string;
  /** 照他点的、写的写一页：done 是写好了放上树，undo 是整回撤掉 */
  write(picks: FormPicks, text: string, chosen: readonly FormChosen[]): { page: { id: string; title: string }; answer: string; done(): void; undo(): void };
}

/** 照记下的样子写：看中的、他写的、给了没点的、没写进来的 */
const turnOf = (item: WireItem, text: string, picked: readonly FormChosen[]) => ({
  turn: `k${String(item.id).padStart(10, '0')}`, at: new Date().toISOString(), item: `${item.source}/${item.source_id ?? item.id}`, title: titleOf(item),
  picked: picked.map(({ title, texts }) => ({ title, texts })), ...(text && { said: text }),
  passed: ['一张从 1 杯到 4 杯的配比表'], left: [{ title: '豆子记录员：手冲入门三步', why: '没有新内容' }],
});
const titleOf = (item: WireItem) => item.lead.replace(/\s+/g, ' ').slice(0, 24);

export function scriptOf(chosen: readonly WireItem[], topic?: string): KeepScript {
  const page = topicNamed('手冲发酸怎么调'), item = chosen[0]!;
  const ref = (key: string, title: string, author: string) => ({ key, kind: 'item' as const, id: item.id, title, author, source: 'x' });
  return {
    title: titleOf(item),
    told: '这条讲手冲发酸时先调哪一样：作者拿十二杯对着喝，只改水温和粗细。',
    found: '3 条',
    blocks: [
      {
        kind: 'choices', id: 'look', title: '你看中它什么', choices: [
          { id: 'one', text: '一次只改一样，冲一杯尝一杯', note: null, suggested: true },
          { id: 'heat', text: '浅烘、深烘各用多少度', note: null, suggested: true },
          { id: 'chart', text: '一张从 1 杯到 4 杯的配比表', note: null, suggested: false },
        ],
      },
      {
        kind: 'items', id: 'with', title: '一起写进来的收藏', items: [
          { id: 'a', ref: ref('x/a', '浅烘豆子酸不是你的问题', '周末烘豆'), relation: 'adds', note: '豆子烘得浅，本来就带点酸', on: true },
          { id: 'b', ref: ref('x/b', '水开了直接冲就行', '一间小咖啡'), relation: 'against', note: '他说不用放凉，和这条的 94 度对不上', on: true },
          { id: 'c', ref: ref('x/c', '手冲入门三步', '豆子记录员'), relation: 'same', note: '没有新内容', on: false },
        ],
      },
      { kind: 'page', id: 'page', title: '写进', pages: [{ id: 'new', title: page.name, note: '新的一页，咖啡' }, { id: 'old', title: '水温多少合适', note: '已有 2 条收藏' }] },
    ],
    ...(topic && { send: '补进这一页' }),
    write(_picks, text, picked) {
      let back = () => {};
      return {
        page: { id: page.id, title: page.name },
        answer: '写好了：三件事，一处说法相反。',
        done: () => void (back = keepTurn(page.id, turnOf(item, text, picked))),
        undo: () => back(),
      };
    },
  };
}
