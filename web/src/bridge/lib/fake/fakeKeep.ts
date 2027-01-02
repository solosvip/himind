// 假外框里的一起整理（知识库第 42 张，照后台的样子回）：点了「存到知识库」，一步步读这一条、在全部收藏里找、逐条看，摆出一屏；
// 交出去以后把原因、分类改到那条收藏上，写那几页、逐句核对，答一句、指着写好的几页，撤得回去。一屏里写什么、写成什么样在 fakeKeepSamples.ts。
import type { Category } from '../categoryProtocol';
import type { FormBlock, FormChosen, FormPicks } from '../assistantForm';
import type { WireItem } from '../protocol';
import { scriptOf, type KeepScript, type KeepTurn } from './fakeKeepSamples';

/** 和 AssistantForm 一样，只是说明没有就不写 */
export type WireForm = { id: number; send: string; rest: string; blocks: FormBlock[] };

export interface FakeKeepAround {
  items(): readonly WireItem[];
  categories(): readonly Category[];
  put(next: { items?: WireItem[]; categories?: Category[] }, ids: number[]): void;
  /** 知识库变了 */
  kb(ids?: string[]): void;
}

/** 为什么收、分类那两行胶囊：里面的编号就是原因、分类的编号 */
const LABELS = { why: 'reasons', kind: 'categories' } as const;

/** 记下来的名字短一点：页底左边那一栏放得下 */
const SHORT: Record<string, string> = { use: '以后用在', with: '一起写的' };

/** 选了什么。一样都没选的是照推荐的写；胶囊没动过的也算推荐的 */
function chosenOf(blocks: readonly FormBlock[], picks: FormPicks, touched: readonly string[]): FormChosen[] {
  return blocks.flatMap((block): FormChosen[] => {
    const on = picks[block.id] ?? [], row = (texts: string[],
        advised = false) => (texts.length ? [{ title: SHORT[block.id] ?? block.title, texts, ...(advised && { advised: true as const }) }] : []);
    if (block.kind === 'labels') {
      return row([...block.labels, ...block.others].filter((one) => on.includes(one.id)).map((one) => one.text),
          !touched.some((one) => one.startsWith(`${block.id}/`)));
    }
    if (block.kind === 'items') return row(block.items.filter((one) => on.includes(one.id))
        .map(({ ref }) => [ref.author, ref.title].filter(Boolean).join('：')));
    if (block.kind !== 'choices') return [];
    const mine = block.choices.filter((one) => on.includes(one.id));
    return row((mine.length ? mine : block.choices.filter((one) => one.suggested)).map((one) => one.text), !mine.length);
  });
}

export function fakeKeep({ items, categories, put, kb }: FakeKeepAround) {
  let next = 1;
  let talking: KeepScript['talk'];
  const open = new Map<number, { item: number; script: KeepScript }>(), written = new Map<number, () => void>(), undone = new Set<number>();
  /** 改这条收藏的原因、分类：回退回去的办法 */
  const label = (id: number, { blocks }: KeepScript, picks: FormPicks) => {
    const change = (to: Partial<WireItem>) => put({ items: items().map((one) => (one.id === id ? { ...one, ...to } : one)) }, [id]);
    const { reasons, categories: shelves, ai_categories: placed } = items().find((one) => one.id === id)!;
    const to = Object.fromEntries(Object.entries(LABELS).flatMap(([block, field]) => (blocks.some((one) => one.id === block)
        ? [[field, (picks[block] ?? []).map(Number)]] : [])));
    change({ ...to, ...('categories' in to && { ai_categories: [] }) });
    return () => change({ reasons, categories: shelves, ai_categories: placed });
  };
  return {
    /** 读、找、看，最后摆出一屏 */
    begin(ids: readonly number[], topic: string | undefined) {
      const chosen = ids.flatMap((id) => items().find((one) => one.id === id) ?? []);
      const script = chosen[0] ? scriptOf(chosen, topic, categories()) : null;
      if (!script) return null;
      const id = next++;
      open.clear();
      open.set(id, { item: chosen[0]!.id, script });
      const { told, found, blocks, send = '写到知识树上', rest = '按推荐写' } = script;
      talking = script.talk;
      return {
        title: script.title,
        steps: [{ kind: 'alike' as const }, { kind: 'weigh' as const, what: found }],
        answer: told,
        said: talking ? { replies: talking.replies } : { form: { id, send, rest, blocks } satisfies WireForm },
      };
    },
    /** 正聊着一条收藏：他回的这一句怎么接。没在聊的是 null */
    reply(line: number, said: string) {
      if (!talking) return null;
      const { answer, replies, page }: KeepTurn = talking.reply(said);
      return {
        steps: page ? [{ kind: 'think' as const }, { kind: 'page' as const, what: page.title }, { kind: 'proof' as const }] : [{ kind: 'think' as const }],
        finish() {
          if (!page) return { answer, ...(replies && { replies }) };
          page.done();
          kb([page.id]);
          written.set(line, page.undo);
          return { answer: `${answer}[[${page.id}]]`, refs: [{ key: page.id, kind: 'topic' as const, title: page.title }], ...(replies && { replies }) };
        },
      };
    },
    /** 交出来了：写那几页。已经交过的、又来了一屏的是 null */
    fill(line: number, id: number, picks: FormPicks, touched: readonly string[], text: string) {
      const held = open.get(id);
      if (!held) return null;
      open.delete(id);
      const { item, script } = held, all = chosenOf(script.blocks, picks, touched),
          labels = script.blocks.filter((one) => one.kind === 'labels').map((one) => one.title);
      const { pages, answer, done, undo } = script.write(picks, text, all);
      return {
        /** 用户说的那一格里：胶囊他动过的才写 */
        chosen: all.filter((one) => !(one.advised && labels.includes(one.title))),
        pages,
        finish() {
          const back = label(item, script, picks);
          done();
          if (pages.length) kb(pages.map((one) => one.id));
          written.set(line, () => (undo(), back()));
          return { answer: `${answer}${pages.map((one) => `[[${one.id}]]`).join('')}`,
              refs: pages.map((one) => ({ key: one.id, kind: 'topic' as const, title: one.title })) };
        },
      };
    },
    undoOf: (line: number) => (undone.has(line) ? ('done' as const) : written.has(line) ? ('can' as const) : undefined),
    undo(line: number) {
      written.get(line)?.();
      written.delete(line);
      undone.add(line);
      kb();
    },
  };
}
