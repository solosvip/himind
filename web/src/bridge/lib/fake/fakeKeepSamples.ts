// 「存到知识库」时助手怎么聊、写成的是哪一页（fakeKeep.ts 用）。全是编的：不管点的是哪一条，都当它讲手冲。
import type { WireItem } from '../protocol';
import { keepTurn } from './fakeKnowledgeChange';
import { topicNamed } from './fakeKnowledgeNames';

/** 指着的一条收藏、一页 */
export interface KeepRef {
  key: string;
  kind: 'item' | 'topic';
  title: string;
  id?: number;
  author?: string;
  source?: string;
}

/** 助手说的一段 */
export interface KeepTurn {
  answer: string;
  refs?: KeepRef[];
  /** 他可能会回的几句 */
  replies?: string[];
  /** 写进去的那一页：put 是写好了放上树，回整回撤掉的办法 */
  page?: { title: string; put(): () => void };
}

const PAGE = '手冲发酸怎么调';
const WRITE = '写成一页', SKIP = '先不写';
const titleOf = (item: WireItem) => item.lead.replace(/\s+/g, ' ').slice(0, 24);

/** 聊这几条，other 是说着说着提到的另一条。topic 是要补进去的那一页；他回的这一句不是在说它的，reply 回 null */
export function keepScript(chosen: readonly WireItem[], other: WireItem, topic: string | undefined) {
  const item = chosen[0]!, title = titleOf(item);
  const near: KeepRef = { key: 'x/b', kind: 'item', title: '水开了直接冲就行', id: other.id, author: '一间小咖啡', source: 'x' };
  const said: string[] = [], picked: string[] = [];
  let given: string[] = [], written = topic !== undefined;
  const tell = (turn: KeepTurn): KeepTurn => ((given = turn.replies ?? []), turn);
  const write = (): KeepTurn => {
    const page = topicNamed(PAGE), isNew = !written, turn = {
      turn: `k${String(item.id).padStart(8, '0')}${said.length + picked.length}`, at: new Date().toISOString(),
      item: `${item.source}/${item.source_id ?? item.id}`, title,
      picked: picked.length ? [{ title: '你回的', texts: [...picked] }] : [], ...(said.length && { said: said.join('\n') }),
    };
    return tell({
      answer: `${isNew ? '写好了，放在知识树的「咖啡」下面。我自己补的 1 条，行末写明了。' : '改好了：改了 1 条，别的没动。点「改过」能看到原来怎么写的。'}[[${page.id}]]`,
      refs: [{ key: page.id, kind: 'topic', title: page.name }],
      page: {
        title: page.name,
        put() {
          const back = keepTurn(page.id, turn), had = written;
          written = true;
          return () => (back(), void (written = had));
        },
      },
    });
  };
  return {
    title,
    view: (): KeepTurn => tell({
      answer: `${topic ? '这几条和那一页讲的是同一件事' : '这条讲手冲发酸时先调哪一样'}：他拿十二杯对着喝，只改水温和粗细，先磨细一点，还酸再把水温往上加。\n\n`
        + '你存过的另一条说法相反，说水开了直接冲就行[[x/b]]。两边的豆子不一样：深烘的怕烫，浅烘的不怕，所以不是谁错了。\n\n'
        + '该留下的是调的先后，和尝到什么算对。',
      refs: [near],
      replies: topic ? ['补进去', '哪几处不一样', SKIP] : [WRITE, '浅烘、深烘各用多少度', SKIP],
    }),
    reply(words: string): KeepTurn | null {
      (given.includes(words) ? picked : said).push(words);
      if (words === SKIP) return tell({ answer: '好，原文留着，以后想写再叫我。' });
      if (/[？?]$|多少|为什么|哪|不一样/.test(words)) {
        return tell({ answer: '浅烘用 94 度上下，深烘降到 88 度左右[[x/b]]。再低就容易淡，没必要。', refs: [near], replies: [written ? '照这样改' : WRITE, SKIP] });
      }
      if (/写|补|改|删/.test(words)) return write();
      (given.includes(words) ? picked : said).pop();
      return null;
    },
  };
}
