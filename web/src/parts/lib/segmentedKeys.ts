// 分段切换（Segmented.tsx）的键盘：和单选一组一样，Tab 进来停在哪一格、←→（↑↓）Home End 换到哪一格。
// 用不上的那几格（option.disabled）跳过：Tab 不停在它上面，换选中时也不落到它上面。
/** count：写在字后面的浅灰数字（列表右上角的「未读 3」）；没有或是 0 不写 */
export type SegmentedOption<V extends string> = { value: V; label: string; disabled?: boolean; count?: number };

/** Tab 进来停在第几格：选中的那格能选就是它，不然是第一个能选的；一格都不能选是 -1 */
export function tabStop<V extends string>(options: readonly SegmentedOption<V>[], value: V): number {
  const at = options.findIndex((option) => option.value === value);
  if (at >= 0 && !options[at]!.disabled) return at;
  return options.findIndex((option) => !option.disabled);
}

const MOVES: Record<string, 1 | -1 | 'first' | 'last'> = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1, Home: 'first', End: 'last' };

/** 按了 key 换到第几格（到头了停在头上）；不是换选中的键、一格都不能选是 undefined */
export function keyStep<V extends string>(options: readonly SegmentedOption<V>[], value: V, key: string): number | undefined {
  const move = MOVES[key];
  const usable = options.flatMap((option, i) => (option.disabled ? [] : [i]));
  if (move === undefined || usable.length === 0) return undefined;
  const at = usable.findIndex((i) => options[i]!.value === value);
  const last = usable.length - 1;
  const to = move === 'first' ? 0 : move === 'last' ? last : at + move;
  return usable[Math.min(last, Math.max(0, to))];
}
