// 一套：先做几张图、再拿它们做成片子的，前几步（steps 写着是哪几条，照先后）收在最后做成的那条里，墙上只露成品，点开照先后一步步看。
// 成品不在眼前这一份里（移走了、彻底删了）的，前几步照平常一条条露着。
import type { Prompt } from '../../bridge';

interface Sets {
  steps: ReadonlyMap<number, readonly Prompt[]>;
  tucked: ReadonlySet<number>;
}
const known = new WeakMap<readonly Prompt[], Sets>(), NONE: readonly Prompt[] = [];

function setsIn(prompts: readonly Prompt[]): Sets {
  const had = known.get(prompts);
  if (had) return had;
  const made = prompts.filter((one) => one.steps.length > 0);
  const byId = new Map(made.length ? prompts.map((one) => [one.id, one]) : []);
  const steps = new Map(made.map((one) => [one.id, one.steps.flatMap((id) => byId.get(id) ?? [])]));
  const sets = { steps, tucked: new Set([...steps.values()].flat().map((one) => one.id)) };
  known.set(prompts, sets);
  return sets;
}

/** 做这一条以前要先做的，照先后；自己就能用的是空的 */
export const stepsOf = (prompts: readonly Prompt[], id: number): readonly Prompt[] => setsIn(prompts).steps.get(id) ?? NONE;

/** 收在成品里，墙上不单独露 */
export const tucked = (prompts: readonly Prompt[], { id }: Pick<Prompt, 'id'>): boolean => setsIn(prompts).tucked.has(id);
