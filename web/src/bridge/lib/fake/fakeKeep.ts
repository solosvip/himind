// 假外框里的「存到知识库」（知识库第 42 张，照后台的样子回）：点了以后认图里的字、在全部收藏里找，说怎么看、给几句回话；
// 他回一句接一句，叫它写才写那一页、逐句核对，答一句、指着那一页，撤得回去。说什么、写成什么样在 fakeKeepSamples.ts。
import type { WireItem } from '../protocol';
import { keepScript, type KeepTurn } from './fakeKeepSamples';

export interface FakeKeepAround {
  items(): readonly WireItem[];
  /** 知识库变了 */
  kb(ids?: string[]): void;
}

const THINK = { kind: 'think' as const };

export function fakeKeep({ items, kb }: FakeKeepAround) {
  let talking: ReturnType<typeof keepScript> | null = null;
  const written = new Map<number, () => void>(), undone = new Set<number>();
  const spoken = ({ answer, refs = [], replies }: KeepTurn) => ({ answer, refs, ...(replies && { replies }) });
  return {
    /** 读、认图、找，最后说怎么看 */
    begin(ids: readonly number[], topic: string | undefined) {
      const chosen = ids.flatMap((id) => items().find((one) => one.id === id) ?? []);
      if (!chosen.length) return null;
      const script = talking = keepScript(chosen, items().find((one) => !ids.includes(one.id)) ?? chosen[0]!, topic);
      return {
        title: script.title,
        steps: [{ kind: 'picture' as const, what: '2 / 3' }, ...(topic ? [] : [{ kind: 'alike' as const }]), THINK],
        finish: () => spoken(script.view()),
      };
    },
    /** 正聊着：他回的这一句怎么接。没在聊、说的是别的事是 null */
    reply(line: number, said: string) {
      const turn = talking?.reply(said), page = turn?.page;
      return turn ? {
        steps: page ? [THINK, { kind: 'page' as const, what: page.title }, { kind: 'proof' as const }] : [THINK],
        finish() {
          if (page) {
            written.set(line, page.put());
            kb(turn.refs?.map((one) => one.key));
          }
          return spoken(turn);
        },
      } : null;
    },
    /** 换了一段聊天 */
    leave: () => void (talking = null),
    undoOf: (line: number) => (undone.has(line) ? ('done' as const) : written.has(line) ? ('can' as const) : undefined),
    undo(line: number) {
      written.get(line)?.();
      written.delete(line);
      undone.add(line);
      kb();
    },
  };
}
