// 文字那一类：左边一格格是什么，正读着哪一条、停在哪个合集上。正要去的（点了侧栏的一组、提示条上的「查看」）先算；
// 没定过的、换了搜的以后读头一条；原来那条没有了的，读顶上来的那条。
import { useEffect, useMemo, useRef } from 'react';
import { isBundle, type Aim, type ComingItem, type Prompts, type Shelf } from '../../prompts';
import { groupsOf, openOf, stopsOf, withHome } from './entries';

function wanted(aim: Aim | null, shelves: readonly Shelf[]): number | string | null {
  if (!aim) return null;
  if ('prompt' in aim) return aim.prompt;
  if ('bundle' in aim) return aim.bundle;
  const first = aim.shelf === null ? undefined : shelves.find((one) => one.key === aim.shelf)?.cells[0];
  return first ? (isBundle(first) ? first.key : first.id) : null;
}

export function useReading({ store, view: { open, aim, spread } }: Prompts, shelves: readonly Shelf[], coming: readonly ComingItem[]) {
  const was = useRef(0), want = wanted(aim, shelves) ?? open, all = useMemo(() => withHome(spread, shelves, want), [spread, shelves, want]);
  const groups = useMemo(() => groupsOf(shelves, coming, all), [shelves, coming, all]), stops = useMemo(() => stopsOf(groups), [groups]);
  const found = stops.findIndex((one) => openOf(one) === want);
  const at = found >= 0 ? found : want === null ? 0 : Math.min(was.current, stops.length - 1), reading = stops[at] ?? null;
  useEffect(() => {
    was.current = at;
    if (reading && openOf(reading) !== open) store.set({ open: openOf(reading) });
  });
  return { groups, stops, at, reading };
}
