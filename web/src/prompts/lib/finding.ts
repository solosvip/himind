// 别处要在提示词里找：四类一起，每个词都要有，新存的在前。还没装过的先装上。
import type { Prompt, PromptKind, WindowShell } from '../../bridge';
import { KIND_NAMES } from './kinds';
import { termsOf } from './match';
import { promptData } from './promptData';
import { choose } from './shelves';

export async function findPrompts(shell: WindowShell, q: string): Promise<Prompt[]> {
  const data = promptData(shell), terms = termsOf(q);
  if (!terms.length) return [];
  await data.from([]);
  const { prompts, categories } = data.get();
  const kinds = Object.keys(KIND_NAMES) as PromptKind[];
  return kinds
    .flatMap((kind) => choose(prompts, kind, { terms, starred: false, model: null }, categories))
    .sort((a, b) => b.saved.getTime() - a.saved.getTime());
}
