// 一类提示词的一面墙（四类都照它）：把分好组的提示词、合集和正在来的几条排成一面，点开一条在那一排下面展开，再换一条、复制它。
// 合集占一格，点它在那一排下面摊开，里面的和外面的一样用；摊开、收起以前，展开着的那条先收好。
// 怎么排、一格画成什么、展开的那块里是什么，各类自己给（KindLook：PictureWall、FilmWall、TextWall）。
// 展开着哪条、摊开着哪几个合集、可替换的地方填了什么都在 promptView 里：离开这一页再回来还在。
import { useCallback, useEffect, useImperativeHandle, useMemo, useRef, type MouseEvent, type ReactNode, type Ref } from 'react';
import type { Prompt } from '../../bridge';
import {
  bundleOf, fillIn, fillsIn, inFace, inView, narrowed, stepsOf, type ComingItem, type Fills, type Prompts, type Shelf, type ShelfKey,
} from '../../prompts';
import type { BundleCellProps } from './bundleCells';
import { bundleKey, comingKey, groupsOf, keyOf, type Entry } from './entries';
import type { Box } from './mosaic';
import type { Tier } from './pictureRows';
import { px } from './sizes';
import { TrayTop } from './TrayTop';
import type { UnfoldProps } from './Unfold';
import { UnfoldSteps } from './UnfoldSteps';
import type { PromptActs } from './usePromptActs';
import { useTidy } from './useTidy';
import { Wall, type CellState, type PanelState, type WallHandle } from './Wall';
import type { Flight, OpenPanel, Rect } from './wallMotion';
import { keepPlan, planWall, type WallPlan, type WallRow } from './wallPlan';

/** 对墙能做的：去一组、换一条、复制展开着的那条、收起它 */
export interface WallControls {
  toShelf(key: ShelfKey | null, jump: boolean): void;
  /** 没有展开着的回 false */
  step(by: 1 | -1): boolean;
  copy(): boolean;
  /** 展开着的这条放、停；没有能放的回 false */
  play(): boolean;
  /** 展开着的是这一条就收起来，收完了回话；不是它的当场回话 */
  fold(id: number): Promise<void>;
  /** 摊开、收起一个合集（认它用的 key），走完了回话；本来就是那样的当场回话 */
  turn(bundle: string, on: boolean): Promise<void>;
  /** 滚到摊开着的一个合集 */
  toBundle(bundle: string): void;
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

/** 画一格要的 */
export interface CellProps extends CellState {
  prompt: Prompt;
  /** 做它以前要先做的几步；自己就能用的是空的 */
  steps: readonly Prompt[];
  /** 出自哪个合集：没收着、一条条露着的时候（搜着、筛着，废纸篓里）才写 */
  home: string | null;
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
  /** 铺的是一格格的字（文字那一类） */
  notes?: boolean;
  /** 一排和一排之间 */
  gap: number;
  /** 一组怎么分成一排排 */
  arrange(some: readonly Entry[]): readonly WallRow[];
  renderCell(cell: CellProps): ReactNode;
  renderBundle(cell: BundleCellProps): ReactNode;
  /** 合集那一格的小格子里的画面，摊开时怎么对上里面那一条 */
  flight: Flight;
  renderComing(one: ComingItem, box: Box): ReactNode;
  renderPanel(panel: UnfoldProps): ReactNode;
  /** 点开、收起时画面从墙上的哪一块飞起来、缩回哪一块；不写是那一格的画面 */
  faceAt?(prompt: Prompt, cell: HTMLElement): Rect | null;
  /** 又点了展开着的那条；不写是收起 */
  again?(face: number): void;
  play?(): boolean;
}

/** 隔这么久以内的两下算连着点 */
const TWICE_MS = 300;
/** 文字没有「最近」：正在来的单开的一组叫这个 */
const COMING = '正在整理';

export function KindWall(all: KindWallProps & KindLook) {
  const { label, notes = false, gap, arrange, renderCell, renderBundle, renderComing, renderPanel, faceAt, again, play, flight, ...props } = all;
  const { prompts, shelves, coming, width, high, terms, acts } = props, { store, view } = prompts, { spread } = view;
  const wall = useRef<WallHandle>(null), copyNow = useRef<(() => void) | null>(null);
  /** 哪条是怎么点开的：那一刻它露着第几张（第几秒）、是不是键盘点的 */
  const how = useRef({ id: 0, face: 0, keyed: false });
  const groups = useMemo(() => groupsOf(shelves, coming, spread, notes ? COMING : undefined), [shelves, coming, spread, notes]);
  const entries = useMemo(() => {
    const some = groups.flatMap((one) => one.entries);
    return new Map(some.flatMap((one) => [one, ...(one.spread ?? [])]).map((one) => [one.key, one]));
  }, [groups]);
  const kept = useRef<WallPlan | null>(null), plan = useMemo(() => {
    const [head, pad] = [px('--prompt-head'), px('--prompt-pad')];
    return (kept.current = keepPlan(kept.current, planWall(groups, arrange, { head, between: px('--prompt-between'), gap, lid: pad + head, foot: pad })));
  }, [groups, arrange, gap]);

  const opened = view.open === null ? null : keyOf(view.open), open = opened !== null && entries.has(opened) ? opened : null;
  useTidy(prompts, shelves);
  useEffect(() => {
    // 展开着的那条没有了
    if (view.open !== null && !shelves.some((one) => one.prompts.some(({ id }) => id === view.open))) store.set({ open: null });
  }, [view.open, shelves, store]);

  /** 刚点开一条、刚摊开或收好一个合集的那一刻 */
  const turned = useRef(-TWICE_MS);
  // 连着点两下的，第二下不算：它落在正飞过去的画面上会又收起来（视频是停住），落在刚换到鼠标底下的别的条上会点开它
  const onTap = useCallback((event: MouseEvent) => {
    if (event.detail > 0 && performance.now() - turned.current < TWICE_MS) event.stopPropagation();
  }, []);
  const onOpen = useCallback((prompt: Prompt, face: number, keyed: boolean) => {
    if (store.get().open === prompt.id) return latest.current.again ? latest.current.again(face) : store.set({ open: null });
    how.current = { id: prompt.id, face, keyed };
    turned.current = performance.now();
    store.set({ open: prompt.id });
  }, [store]);
  const turning = useRef(false);
  const turn = useCallback(async (bundle: string, on: boolean) => {
    if (turning.current || store.get().spread.includes(bundle) === on) return;
    turning.current = true;
    const { open } = latest.current;
    if (open !== null) {
      const folded = wall.current?.folded(open);
      store.set({ open: null });
      await folded;
    }
    if (on) wall.current?.spread(bundleKey(bundle));
    else await wall.current?.gather(bundleKey(bundle));
    turning.current = false;
    turned.current = performance.now();
    store.spread(bundle, on);
  }, [store]);
  const bornAt = useCallback((key: string) => {
    const one = entries.get(key), item = (one?.prompt ?? one?.bundle?.prompts[0])?.item;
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
    turn,
    toBundle: (bundle) => wall.current?.toCell(bundleKey(bundle)),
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

  const loose = view.bin || narrowed(view), existing = inView(prompts.state, view);
  const cell = (key: string, state: CellState) => {
    const { prompt, bundle, coming: one, spread } = entries.get(key)!, { box } = plan.byKey.get(key)!;
    if (bundle) return renderBundle({ bundle, spread: spread !== undefined, width: box.w, height: box.h, onTurn: turn });
    if (!prompt) return one && renderComing(one, box);
    const home = loose && bundleOf(prompt) !== null ? prompt.collection : null;
    const fills = fillsIn(prompt, view.fills.get(prompt.id));
    return renderCell({ ...state, prompt, steps: stepsOf(existing, prompt.id), home, width: box.w, height: box.h, terms, fills, onOpen, onCopy: acts.onCopy });
  };
  const panel = ({ key, face }: OpenPanel, state: PanelState) => {
    const prompt = entries.get(key)?.prompt;
    if (!prompt) return null;
    const steps = stepsOf(existing, prompt.id).map((one) => inFace(one, view));
    const props: UnfoldProps = {
      ...acts, prompt, face, width, state, terms, view: high, copyRef: copyNow, fills: fillsIn(prompt, view.fills.get(prompt.id)),
      onHome: loose && !view.bin ? acts.onHome : null,
      onFill: (one, raw, to) => fillIn(store, one, raw, to), onUnfill: (one) => store.unfill(one.id), onClose: () => store.set({ open: null }),
    };
    if (!steps.length) return renderPanel(props);
    return (
      <UnfoldSteps {...props} steps={steps} at={view.step} onStep={(step) => store.set({ step })}
        fillsOf={(one) => fillsIn(one, view.fills.get(one.id))} render={renderPanel} />
    );
  };
  const tray = (key: string) => {
    const bundle = entries.get(key)?.bundle;
    return bundle && <TrayTop bundle={bundle} onItem={acts.onItem} onMore={acts.onBundle} onClose={() => void turn(bundle.key, false)} />;
  };
  const { id, face, keyed } = how.current;
  const rectAt = faceAt && ((key: string, at: HTMLElement) => {
    const prompt = entries.get(key)?.prompt;
    return prompt ? faceAt(prompt, at) : null;
  });
  return (
    <Wall ref={wall} plan={plan} notes={notes} label={label} width={width} asked={props.asked} place={props.place} resume={props.resume}
      resizing={props.resizing}
      open={open === null ? null : { key: open, ...(id === view.open ? { face, keyed } : { face: 0, keyed: false }) }}
      onShelf={(at) => at !== view.at && store.set({ at })} renderCell={cell} renderPanel={panel} renderTray={tray}
      flight={flight} bornAt={bornAt} faceAt={rectAt} onTap={onTap} />
  );
}
