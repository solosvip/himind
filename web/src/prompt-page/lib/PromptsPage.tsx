// 「提示词」那一页（提示词第 02 张）：一类一面，在工具栏的标题那儿换（KindTitle）。换类时新的一面从旁边淡进来，从最上面看起；离开这一页再回来，还在原处。
// 存着的一次全装在窗口里（prompts 的 promptData），搜、筛、分组都当场算；看哪一类、展开着哪条记在 promptView。
// 废纸篓（提示词第 06 张）也是这一页，只画里面的，不分组；进去是从右边来，出来从左边来。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode, type RefObject } from 'react';
import { PROMPT_KINDS, type Prompt, type WindowShell } from '../../bridge';
import { animate, layerOpen, scrollParent, tokenMs, tokenText, useNow } from '../../parts';
import { inView, KIND_NAMES, narrowed, shelvesOf, termsOf, tucked, usePrompts } from '../../prompts';
import { BinLine } from './BinLine';
import { Blank } from './Blank';
import { SaidLine } from './Copied';
import { FilmWall, WebWall } from './FilmWall';
import { onPromptKeys } from './keys';
import type { WallControls } from './KindWall';
import { PAGE_BODY } from './KindTitle';
import { NoneHere, Unread } from './NoneHere';
import { NoticeLine } from './NoticeLine';
import { PageNotice } from './PageNotice';
import { tierOf, type Tier } from './pictureRows';
import { PictureWall } from './PictureWall';
import { px } from './sizes';
import { TextDesk } from './TextDesk';
import { useDismiss } from './useDismiss';
import { usePromptActs } from './usePromptActs';
import './promptsPage.css';

export interface PromptsPageProps {
  shell: WindowShell;
  /** 这一栏多宽（侧栏开合变完以后的） */
  width: number;
  /** 正拖着窗口 */
  resizing: boolean;
  /** 后台没开时那一句说明：写在墙的上面，这时不说别的 */
  offline: ReactNode;
  /** 打开它原来那条收藏 */
  onItem(prompt: Prompt): void;
  openTab(tab: string): void;
}

const HOUR = 3_600_000;
/** 各类一面，各是各的样子 */
const KINDS = { image: PictureWall, video: FilmWall, web: WebWall, text: TextDesk } as const;

export function PromptsPage({ shell, width: lane, resizing, offline, onItem, openTab }: PromptsPageProps) {
  const prompts = usePrompts(shell), { data, state, store, view, found } = prompts, { kind, bin } = view, all = inView(state, view);
  const root = useRef<HTMLDivElement>(null), wall = useRef<WallControls>(null), now = useNow(HOUR);
  const { gutter, high } = useRoom(root), width = Math.max(0, lane - gutter - 2 * px('--row-x'));
  const tier = useTier(width, high, resizing), lift = useLift(PROMPT_KINDS.indexOf(kind) + (bin ? PROMPT_KINDS.length : 0));

  const categories = useMemo(() => state.categories.filter((one) => one.kind === kind), [state.categories, kind]);
  const flat = bin || narrowed(view), shown = found[kind], terms = useMemo(() => termsOf(view.q), [view.q]);
  const shelves = useMemo(() => shelvesOf(shown, categories, flat, now), [shown, categories, flat, now]);
  const coming = useMemo(() => (flat ? [] : state.coming.filter((one) => one.kind === kind && one.phase !== 'failed')), [flat, state.coming, kind]);
  const kept = useMemo(() => new Set(all.filter((one) => !tucked(all, one)).map((one) => one.kind)), [all]);
  const dismiss = useDismiss();
  const { acts, changes, context } = usePromptActs({
    shell, prompts, shelves, onItem, openTab, fold: async (id) => wall.current?.fold(id), turn: async (bundle, on) => wall.current?.turn(bundle, on),
  });

  // 要去一组、去一条、去一个合集：名单到了、墙画好了再走
  const settled = state.status === 'ready' && width > 0, { aim } = view;
  useEffect(() => {
    if (!settled) return;
    const jump = lift.fresh.current;
    lift.fresh.current = false;
    if (!aim) return;
    if ('shelf' in aim) wall.current?.toShelf(aim.shelf, jump);
    if ('bundle' in aim) wall.current?.toBundle(aim.bundle);
    store.set({ aim: null, ...('prompt' in aim && shown.some((one) => one.id === aim.prompt) && { open: aim.prompt }) });
  }, [aim, settled, shown, store, lift]);

  const keys = useRef({ all, shown, view });
  keys.current = { all, shown, view };
  useEffect(() => {
    /** 对展开着的那条做（文字那一类是正读着的，一套的是眼前那一步）；没有的回 false */
    const withOpen = (act: (prompt: Prompt) => void) => {
      const { all, shown, view } = keys.current, whole = shown.find((one) => one.id === view.open);
      const open = (whole && view.step !== null && all.find((one) => one.id === view.step)) || whole;
      if (open) act(open);
      return open !== undefined;
    };
    return onPromptKeys({
      step: (by) => wall.current?.step(by) ?? false,
      move: (by) => wall.current?.move(by) ?? false,
      copy: () => wall.current?.copy() ?? false,
      play: () => wall.current?.play() ?? false,
      star: () => withOpen((one) => one.trashed || acts.onStar(one)),
      trash: () => withOpen(acts.onRemove),
      back() {
        if (layerOpen()) return true;
        const find = document.activeElement?.closest('.prompt-find');
        const { open, kind, spread } = keys.current.view, last = spread.at(-1);
        // 先收展开着的，再收最后摊开的那个合集，再放开搜的。文字那一类一直读着一条，没有收起来这回事
        if (find) (document.activeElement as HTMLElement).blur();
        else if (open !== null && kind !== 'text') store.set({ open: null });
        else if (last !== undefined) void wall.current?.turn(last, false);
        else return store.clear();
        return true;
      },
    });
  }, [acts, store]);

  const size = width >= 1400 ? 'wide' : width < 620 ? 'tiny' : width < 900 ? 'slim' : undefined;
  const none = !kept.has(kind) && !coming.length, KindOf = KINDS[kind];
  const line = bin ? all.length > 0 && <BinLine onEmpty={() => void changes.empty()} />
    : <PageNotice shell={shell} state={state} onRetry={() => data.retry()} openTab={openTab} />;
  return (
    <div ref={root} className="prompts-page" data-size={size}>
      <NoticeLine still={resizing} onMoved={() => wall.current?.moved()}>
        {offline || line}
      </NoticeLine>
      <div key={`${bin}/${kind}`} ref={lift.ref} id={PAGE_BODY} className="prompts-body" role="tabpanel" aria-label={`${KIND_NAMES[kind]}提示词`}
        onClickCapture={dismiss} {...context}>
        {width === 0 || state.status === 'loading' ? null : state.status !== 'ready' ? (
          <Unread offline={state.status === 'offline'} message={state.message} again={() => data.again()} />
        ) : none && !bin ? (
          <Blank kind={kind} width={width} tier={tier} manual={state.manual && !state.unset} inSets={all.some((one) => one.kind === kind)} />
        ) : !shown.length && !coming.length ? (
          <NoneHere view={view} found={found} empty={!all.length} />
        ) : (
          <KindOf ref={wall} asked={JSON.stringify([view.q, view.starred, view.models[kind]])} place={`prompts/${bin ? '废纸篓/' : ''}${kind}`}
            resume={lift.resume} {...{ prompts, shelves, coming, width, high, tier, terms, resizing, acts }} />
        )}
      </div>
      <SaidLine />
    </div>
  );
}

/** 滚动条占掉多宽（系统设成一直显示时才有），工具栏下面露着多高 */
function useRoom(root: RefObject<HTMLElement | null>) {
  const [room, setRoom] = useState({ gutter: 0, high: 0 });
  useLayoutEffect(() => {
    const area = scrollParent(root.current);
    if (!area) return;
    const look = () => {
      const gutter = area.offsetWidth - area.clientWidth, high = Math.round(area.clientHeight - parseFloat(getComputedStyle(area).paddingTop));
      setRoom((was) => (was.gutter === gutter && was.high === high ? was : { gutter, high }));
    };
    look();
    const resized = new ResizeObserver(look);
    resized.observe(area);
    return () => resized.disconnect();
  }, [root]);
  return room;
}

/** 照哪一档挑排法：拖着窗口时不换，松手才换 */
function useTier(width: number, high: number, resizing: boolean): Tier {
  const held = useRef<Tier | null>(null), next = tierOf(width, high), was = held.current;
  if (!was || (!resizing && (was.width !== next.width || was.view !== next.view))) held.current = next;
  return held.current!;
}

/** 换到另一面（side 是从左往右第几面：外面四类，再是废纸篓里四类）：从最上面看起，新的一面从那一边淡进来。
 *  resume：一打开这一页就看着的那一面，接着上回看到的地方；fresh：这一面刚摆上，去一组直接到，不滑 */
function useLift(side: number) {
  const ref = useRef<HTMLDivElement>(null), was = useRef(side), first = useRef<number | null>(side), fresh = useRef(true);
  if (first.current !== side) first.current = null;
  useLayoutEffect(() => {
    const by = side - was.current;
    was.current = side;
    if (!by) return;
    fresh.current = true;
    scrollParent(ref.current)?.scrollTo(0, 0);
    const from = { opacity: 0, transform: `translateX(${Math.sign(by) * px('--prompt-lift')}px)` };
    animate(ref.current!, [from, { opacity: 1, transform: 'none' }], { duration: tokenMs('--t-control'), easing: tokenText('--ease-out') });
  }, [side]);
  return useMemo(() => ({ ref, fresh, get resume() { return first.current !== null; } }), []);
}
