// 一类提示词的一面墙（图片、视频都照它）：把分好组的提示词和正在来的几条排成一面，点开一条在那一排下面展开，再换一条、复制它。
// 怎么排、一格画成什么、展开的那块里是什么，各类自己给（KindLook：PictureWall、FilmWall）。
// 展开着哪条、可替换的地方填了什么都在 promptView 里：离开这一页再回来还在。
import { useCallback, useEffect, useImperativeHandle, useMemo, useRef, type ReactNode, type Ref } from 'react';
import type { Prompt } from '../../bridge';
import { RECENT, type ComingItem, type Fills, type Prompts, type Shelf, type ShelfKey } from '../../prompts';
import type { Box } from './mosaic';
import type { Tier } from './pictureRows';
import { px } from './sizes';
import type { UnfoldProps } from './Unfold';
import type { PromptActs } from './usePromptActs';
import { Wall, type CellState, type PanelState, type WallHandle } from './Wall';
import type { OpenPanel, Rect } from './wallMotion';
import { planWall, type WallGroup, type WallRow } from './wallPlan';

/** 对墙能做的：去一组、换一条、复制展开着的那条、收起它 */
export interface WallControls {
  toShelf(key: ShelfKey | null, jump: boolean): void;
  /** 没有展开着的回 false */
  step(by: 1 | -1): boolean;
  /** ↑ ↓：文字那一类也是换一条；墙不接，回 false，照旧滚页面 */
  move(by: 1 | -1): boolean;
  copy(): boolean;
  /** 展开着的这条放、停；没有能放的回 false */
  play(): boolean;
  /** 展开着的是这一条就收起来，收完了回话；不是它的当场回话 */
  fold(id: number): Promise<void>;
  /** 上面那一行来了、走了 */
  moved(): void;
}

/** 这一页给的 */
export interface KindWallProps {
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
  acts: PromptActs;
  ref: Ref<WallControls>;
}

/** 墙上的一格：一条提示词，或者正在来的一条收藏 */
export interface Entry {
  key: string;
  prompt: Prompt | null;
  coming: ComingItem | null;
}

/** 画一格要的 */
export interface CellProps extends CellState {
  prompt: Prompt;
  width: number;
  height: number;
  terms: readonly string[];
  fills: Fills | undefined;
  onOpen(prompt: Prompt, face: number, keyed: boolean): void;
  onCopy(prompt: Prompt): void;
}

/** 这一类自己的样子 */
interface KindLook {
  label: string;
  /** 一排和一排之间 */
  gap: number;
  /** 一组怎么分成一排排 */
  arrange(some: readonly Entry[]): readonly WallRow[];
  renderCell(cell: CellProps): ReactNode;
  renderComing(one: ComingItem, box: Box): ReactNode;
  renderPanel(panel: UnfoldProps): ReactNode;
  /** 点开、收起时画面从墙上的哪一块飞起来、缩回哪一块；不写是那一格的画面 */
  faceAt?(prompt: Prompt, cell: HTMLElement): Rect | null;
  /** 又点了展开着的那条 */
  again?(face: number): void;
  play?(): boolean;
}

const keyOf = (id: number) => `p${id}`, comingKey = (item: number) => `c${item}`;

/** 分好组的，和正在来的摆在一起 */
export function groupsOf(shelves: readonly Shelf[], coming: readonly ComingItem[]): WallGroup<Entry>[] {
  const groups = shelves.map(({ key, name, prompts }) => ({
    key, name, count: prompts.length, entries: prompts.map((prompt): Entry => ({ key: keyOf(prompt.id), prompt, coming: null })),
  }));
  if (!coming.length) return groups;
  // 正在来的摆在最前面；这会儿没有「最近」那一组的，给它们单开一组
  const first = coming.map((one): Entry => ({ key: comingKey(one.item), prompt: null, coming: one }));
  const [head, ...rest] = groups;
  if (head && (head.key === null || head.key === 'recent')) return [{ ...head, entries: [...first, ...head.entries] }, ...rest];
  return [{ key: head ? 'recent' : null, name: RECENT, count: 0, entries: first }, ...groups];
}

export function KindWall({ label, gap, arrange, renderCell, renderComing, renderPanel, faceAt, again, play, ...props }: KindWallProps & KindLook) {
  const { prompts, shelves, coming, width, high, terms, acts } = props, { store, view } = prompts;
  const wall = useRef<WallHandle>(null), copyNow = useRef<(() => void) | null>(null);
  /** 哪条是怎么点开的：那一刻它露着第几张（第几秒）、是不是键盘点的 */
  const how = useRef({ id: 0, face: 0, keyed: false });
  const groups = useMemo(() => groupsOf(shelves, coming), [shelves, coming]);
  const entries = useMemo(() => new Map(groups.flatMap((one) => one.entries).map((one) => [one.key, one])), [groups]);
  const plan = useMemo(() => planWall(groups, arrange, { head: px('--prompt-head'), between: px('--prompt-between'), gap }), [groups, arrange, gap]);

  const open = view.open !== null && entries.has(keyOf(view.open)) ? keyOf(view.open) : null;
  useEffect(() => {
    // 展开着的那条没有了
    if (view.open !== null && !entries.has(keyOf(view.open))) store.set({ open: null });
  }, [view.open, entries, store]);

  const onOpen = useCallback((prompt: Prompt, face: number, keyed: boolean) => {
    if (store.get().open === prompt.id) return latest.current.again?.(face);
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
  const latest = useRef({ open, step, again, play });
  latest.current = { open, step, again, play };
  // 一直是同一份：墙和上面那一行一起变时，那一行先来叫 moved，这时得还在
  useImperativeHandle(props.ref, () => ({
    toShelf: (key, jump) => wall.current?.toShelf(key, jump),
    moved: () => wall.current?.moved(),
    step: (by) => latest.current.step(by),
    move: () => false,
    play: () => latest.current.open !== null && (latest.current.play?.() ?? false),
    async fold(id) {
      if (latest.current.open !== keyOf(id)) return;
      const folded = wall.current?.folded(keyOf(id));
      store.set({ open: null });
      await folded;
    },
    copy() {
      if (latest.current.open === null || !copyNow.current) return false;
      copyNow.current();
      return true;
    },
  }), []);

  const cell = (key: string, state: CellState) => {
    const { prompt, coming: one } = entries.get(key)!, { box } = plan.byKey.get(key)!;
    if (!prompt) return one && renderComing(one, box);
    return renderCell({ ...state, prompt, width: box.w, height: box.h, terms, fills: view.fills.get(prompt.id), onOpen, onCopy: acts.onCopy });
  };
  const panel = ({ key, face }: OpenPanel, state: PanelState) => {
    const prompt = entries.get(key)?.prompt;
    if (!prompt) return null;
    return renderPanel({
      ...acts, prompt, face, width, state, terms, view: high, copyRef: copyNow, fills: view.fills.get(prompt.id),
      onFill: (one, raw, to) => store.fill(one.id, raw, to), onUnfill: (one) => store.unfill(one.id), onClose: () => store.set({ open: null }),
    });
  };
  const { id, face, keyed } = how.current;
  const rectAt = faceAt && ((key: string, at: HTMLElement) => {
    const prompt = entries.get(key)?.prompt;
    return prompt ? faceAt(prompt, at) : null;
  });
  return (
    <Wall ref={wall} plan={plan} label={label} width={width} asked={props.asked} place={props.place} resume={props.resume} resizing={props.resizing}
      open={open === null ? null : { key: open, ...(id === view.open ? { face, keyed } : { face: 0, keyed: false }) }}
      onShelf={(at) => at !== view.at && store.set({ at })} renderCell={cell} renderPanel={panel} bornAt={bornAt} faceAt={rectAt} />
  );
}
