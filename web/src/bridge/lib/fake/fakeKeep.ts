// 假外框里的一起整理（知识库第 42 张，照后台的样子回）：点了「存到知识库」，一步步读这一条、在全部收藏里找、逐条看，摆出一屏；
// 交出去以后写那一页、逐句核对，答一句、指着写好的那一页，撤得回去。一屏里写什么、写成什么样在 fakeKeepSamples.ts。
import type { FormBlock, FormChosen, FormPicks } from '../assistantForm';
import type { WireItem } from '../protocol';
import { scriptOf, type KeepScript } from './fakeKeepSamples';

/** 和 AssistantForm 一样，只是说明没有就不写 */
export type WireForm = { id: number; send: string; blocks: FormBlock[] };

export interface FakeKeepAround {
  items(): readonly WireItem[];
  /** 知识库变了 */
  kb(ids?: string[]): void;
}

/** 选了什么，写在用户说的那一格里；一样都没选的是照推荐的写 */
function chosenOf(blocks: readonly FormBlock[], picks: FormPicks): FormChosen[] {
  return blocks.flatMap((block): FormChosen[] => {
    const on = picks[block.id] ?? [];
    if (block.kind === 'items') {
      const texts = block.items.filter((one) => on.includes(one.id)).map(({ ref }) => [ref.author, ref.title].filter(Boolean).join('：'));
      return texts.length ? [{ title: block.title, texts }] : [];
    }
    if (block.kind === 'page') return [{ title: block.title, texts: block.pages.filter((one) => on.includes(one.id)).map((one) => one.title) }];
    const all = block.kind === 'table' ? block.columns : block.choices, texts = all.filter((one) => on.includes(one.id));
    const given = texts.length ? texts : all.filter((one) => one.suggested);
    return given.length ? [{ title: block.title, texts: given.map((one) => one.text), ...(!texts.length && { advised: true as const }) }] : [];
  });
}

export function fakeKeep({ items, kb }: FakeKeepAround) {
  let next = 1;
  const open = new Map<number, KeepScript>(), written = new Map<number, () => void>(), undone = new Set<number>();
  return {
    /** 读、找、看，最后摆出一屏 */
    begin(ids: readonly number[], topic: string | undefined) {
      const chosen = ids.flatMap((id) => items().find((one) => one.id === id) ?? []);
      const script = chosen[0] ? scriptOf(chosen, topic) : null;
      if (!script) return null;
      const id = next++;
      open.clear();
      open.set(id, script);
      const { told, found, blocks, send = '写成一页' } = script;
      return {
        title: script.title,
        steps: [{ kind: 'alike' as const }, { kind: 'weigh' as const, what: found }],
        answer: told,
        form: { id, send, blocks } satisfies WireForm,
      };
    },
    /** 交出来了：写那一页。已经交过的、又来了一屏的是 null */
    fill(line: number, id: number, picks: FormPicks, text: string) {
      const script = open.get(id);
      if (!script) return null;
      open.delete(id);
      const chosen = chosenOf(script.blocks, picks), where = script.blocks.find(({ kind }) => kind === 'page')?.title;
      const { page, answer, done, undo } = script.write(picks, text, chosen.filter((one) => one.title !== where));
      return {
        chosen,
        page,
        finish() {
          done();
          kb([page.id]);
          written.set(line, undo);
          return { answer: `${answer}[[${page.id}]]`, refs: [{ key: page.id, kind: 'topic' as const, title: page.title }] };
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
