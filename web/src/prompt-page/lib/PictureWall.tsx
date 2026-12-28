// 图片那面墙：把分好组的提示词和正在来的几条排成一面（怎么拼在 pictureRows），一格是一张图（PictureCell），点开在那一排下面展开（Unfold）。
// 展开着哪条、可替换的地方填了什么都在 promptView 里：离开这一页再回来还在。
import { useCallback, useEffect, useImperativeHandle, useMemo, useRef, type Ref } from 'react';
import type { Prompt } from '../../bridge';
import { RECENT, type ComingItem, type Prompts, type Shelf, type ShelfKey } from '../../prompts';
import { Coming } from './Coming';
import { PictureCell } from './PictureCell';
import { pictureRows, shotsOf, wallRatio, type Tier } from './pictureRows';
import { px } from './sizes';
import { Unfold, type UnfoldActs } from './Unfold';
import { Wall, type CellState, type PanelState, type WallHandle } from './Wall';
import type { OpenPanel } from './wallMotion';
import { planWall, type WallGroup } from './wallPlan';

/** 对墙能做的：去一组、换一条、复制展开着的那条 */
export interface WallControls {
  toShelf(key: ShelfKey | null, jump: boolean): void;
  /** 没有展开着的回 false */
  step(by: 1 | -1): boolean;
  copy(): boolean;
  /** 上面那一行来了、走了 */
  moved(): void;
}

export interface PictureWallProps {
  prompts: Prompts;
  shelves: readonly Shelf[];
  coming: readonly ComingItem[];
  /** 墙多宽，工具栏下面露着多高，照哪一档挑排法 */
  width: number;
  high: number;
  tier: Tier;
  /** 搜的、筛的写成一串；搜的词 */
  asked: string;
  terms: readonly string[];
  resizing: boolean;
  resume: boolean;
  place: string;
  acts: Pick<UnfoldActs, 'onCopy' | 'onStar' | 'onItem'>;
  ref: Ref<WallControls>;
}

interface Entry {
  key: string;
  ratio: number;
  prompt: Prompt | null;
  coming: ComingItem | null;
}

const FRESH = { width: 4, height: 3 };
const keyOf = (id: number) => `p${id}`, comingKey = (item: number) => `c${item}`;

function groupsOf(shelves: readonly Shelf[], coming: readonly ComingItem[]): WallGroup<Entry>[] {
  const groups = shelves.map(({ key, name, prompts }) => ({
    key, name, count: prompts.length,
    entries: prompts.map((prompt): Entry => ({ key: keyOf(prompt.id), ratio: wallRatio(shotsOf(prompt)[0] ?? FRESH), prompt, coming: null })),
  }));
  if (!coming.length) return groups;
  // 正在来的摆在最前面；这会儿没有「最近」那一组的，给它们单开一组
  const first = coming.map((one): Entry => ({ key: comingKey(one.item), ratio: wallRatio(one.cover ?? FRESH), prompt: null, coming: one }));
  const [head, ...rest] = groups;
  if (head && (head.key === null || head.key === 'recent')) return [{ ...head, entries: [...first, ...head.entries] }, ...rest];
  return [{ key: head ? 'recent' : null, name: RECENT, count: 0, entries: first }, ...groups];
}

export function PictureWall(props: PictureWallProps) {
  const { prompts, shelves, coming, width, high, tier, terms, acts } = props, { store, view } = prompts;
  const wall = useRef<WallHandle>(null), copyNow = useRef<(() => void) | null>(null);
  /** 哪条是怎么点开的：那一刻它露着第几张、是不是键盘点的 */
  const how = useRef({ id: 0, face: 0, keyed: false });
  const groups = useMemo(() => groupsOf(shelves, coming), [shelves, coming]);
  const entries = useMemo(() => new Map(groups.flatMap((one) => one.entries).map((one) => [one.key, one])), [groups]);
  const plan = useMemo(() => {
    const gap = px('--prompt-gap'), arrange = (some: readonly Entry[]) => pictureRows(some.map((one) => one.ratio), width, tier, gap);
    return planWall(groups, arrange, { head: px('--prompt-head'), between: px('--prompt-between'), gap });
  }, [groups, width, tier]);

  const open = view.open !== null && entries.has(keyOf(view.open)) ? keyOf(view.open) : null;
  useEffect(() => {
    // 展开着的那条没有了
    if (view.open !== null && !entries.has(keyOf(view.open))) store.set({ open: null });
  }, [view.open, entries, store]);

  const onOpen = useCallback((prompt: Prompt, face: number, keyed: boolean) => {
    how.current = { id: prompt.id, face, keyed };
    store.set({ open: prompt.id });
  }, [store]);
  const bornAt = useCallback((key: string) => {
    const item = entries.get(key)?.prompt?.item;
    return item ? comingKey(item) : null;
  }, [entries]);
  const step = (by: 1 | -1) => {
    if (open === null) return false;
    const order = plan.cells.filter((one) => entries.get(one.key)?.prompt), next = order[order.findIndex((one) => one.key === open) + by];
    if (next) onOpen(entries.get(next.key)!.prompt!, 0, false);
    return true;
  };
  const latest = useRef({ open, step });
  latest.current = { open, step };
  // 一直是同一份：墙和上面那一行一起变时，那一行先来叫 moved，这时得还在
  useImperativeHandle(props.ref, () => ({
    toShelf: (key, jump) => wall.current?.toShelf(key, jump),
    moved: () => wall.current?.moved(),
    step: (by) => latest.current.step(by),
    copy() {
      if (latest.current.open === null || !copyNow.current) return false;
      copyNow.current();
      return true;
    },
  }), []);

  const renderCell = (key: string, { out, face, busy }: CellState) => {
    const { prompt, coming: one } = entries.get(key)!, { box } = plan.byKey.get(key)!;
    if (!prompt) return one && <Coming one={one} />;
    return <PictureCell {...{ prompt, terms, out, face, busy, onOpen }} width={box.w} height={box.h} fills={view.fills.get(prompt.id)} onCopy={acts.onCopy} />;
  };
  const renderPanel = (panel: OpenPanel, state: PanelState) => {
    const prompt = entries.get(panel.key)?.prompt;
    if (!prompt) return null;
    return (
      <Unfold {...{ prompt, width, state }} {...acts} fills={view.fills.get(prompt.id)} face={panel.face} view={high} copyRef={copyNow}
        onFill={(one, raw, to) => store.fill(one.id, raw, to)} onUnfill={(one) => store.unfill(one.id)} onClose={() => store.set({ open: null })} />
    );
  };
  const { id, face, keyed } = how.current;
  return (
    <Wall ref={wall} plan={plan} label="图片提示词" width={width} asked={props.asked} place={props.place} resume={props.resume} resizing={props.resizing}
      open={open === null ? null : { key: open, ...(id === view.open ? { face, keyed } : { face: 0, keyed: false }) }}
      onShelf={(at) => at !== view.at && store.set({ at })} {...{ bornAt, renderCell, renderPanel }} />
  );
}
