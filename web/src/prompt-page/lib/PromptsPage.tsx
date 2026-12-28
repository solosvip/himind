// 「提示词」那一页（提示词第 02 张）：三个大字，下面一类一面。换类时新的一面从旁边淡进来，从最上面看起；离开这一页再回来，还在原处。
// 存着的一次全装在窗口里（prompts 的 promptData），搜、筛、分组都当场算；看哪一类、展开着哪条记在 promptView。
import { useEffect, useId, useLayoutEffect, useMemo, useRef, useState, type ReactNode, type RefObject } from 'react';
import { PROMPT_KINDS, type Prompt, type PromptKind, type WindowShell } from '../../bridge';
import { animate, Button, EmptyState, layerOpen, scrollParent, tokenMs, tokenText, useNow } from '../../parts';
import { filledText, KIND_NAMES, narrowed, shelvesOf, termsOf, usePrompts } from '../../prompts';
import { Blank } from './Blank';
import { SaidLine } from './Copied';
import { FilmWall } from './FilmWall';
import { onPromptKeys } from './keys';
import type { WallControls } from './KindWall';
import { KindWords } from './KindWords';
import { NoticeLine } from './NoticeLine';
import { PageNotice } from './PageNotice';
import { tierOf, type Tier } from './pictureRows';
import { PictureWall } from './PictureWall';
import { px } from './sizes';
import { TextDesk } from './TextDesk';
import './promptsPage.css';

export interface PromptsPageProps {
  shell: WindowShell;
  /** 这一栏多宽（侧栏开合变完以后的） */
  width: number;
  /** 正拖着窗口 */
  resizing: boolean;
  /** 后台没开时那一句说明：写在大字和墙之间，这时不说别的 */
  offline: ReactNode;
  /** 打开它原来那条收藏 */
  onItem(prompt: Prompt): void;
  openTab(tab: string): void;
}

const HOUR = 3_600_000;
/** 各类一面，各是各的样子 */
const KINDS = { image: PictureWall, video: FilmWall, text: TextDesk } as const;

export function PromptsPage({ shell, width: lane, resizing, offline, onItem, openTab }: PromptsPageProps) {
  const prompts = usePrompts(shell), { data, state, store, view, found } = prompts, { kind } = view;
  const root = useRef<HTMLDivElement>(null), wall = useRef<WallControls>(null), body = useId(), now = useNow(HOUR);
  const { gutter, high } = useRoom(root), width = Math.max(0, lane - gutter - 2 * px('--row-x'));
  const tier = useTier(width, high, resizing), lift = useLift(kind);

  const categories = useMemo(() => state.categories.filter((one) => one.kind === kind), [state.categories, kind]);
  const flat = narrowed(view), shown = found[kind], terms = useMemo(() => termsOf(view.q), [view.q]);
  const shelves = useMemo(() => shelvesOf(shown, categories, flat, now), [shown, categories, flat, now]);
  const coming = useMemo(() => (flat ? [] : state.coming.filter((one) => one.kind === kind && one.phase !== 'failed')), [flat, state.coming, kind]);
  const kept = useMemo(() => new Set(state.prompts.map((one) => one.kind)), [state.prompts]);

  const acts = useMemo(() => ({
    onCopy: (prompt: Prompt) => shell.copyText(filledText(prompt, store.get().fills.get(prompt.id))),
    onStar: (prompt: Prompt) => void data.star(prompt.id, !prompt.starred),
    onItem,
  }), [shell, store, data, onItem]);

  // 要去一组、去一条：名单到了、墙画好了再走
  const settled = state.status === 'ready' && width > 0, { aim } = view;
  useEffect(() => {
    if (!settled) return;
    const jump = lift.fresh.current;
    lift.fresh.current = false;
    if (!aim) return;
    if ('shelf' in aim) wall.current?.toShelf(aim.shelf, jump);
    store.set({ aim: null, ...('prompt' in aim && shown.some((one) => one.id === aim.prompt) && { open: aim.prompt }) });
  }, [aim, settled, shown, store, lift]);

  const keys = useRef({ shown, view });
  keys.current = { shown, view };
  useEffect(() => onPromptKeys({
    step: (by) => wall.current?.step(by) ?? false,
    move: (by) => wall.current?.move(by) ?? false,
    copy: () => wall.current?.copy() ?? false,
    play: () => wall.current?.play() ?? false,
    star() {
      const open = keys.current.shown.find((one) => one.id === keys.current.view.open);
      if (open) acts.onStar(open);
      return open !== undefined;
    },
    back() {
      if (layerOpen()) return true;
      const find = document.activeElement?.closest('.prompt-find');
      if (find) (document.activeElement as HTMLElement).blur();
      // 文字那一类一直读着一条，没有收起来这回事
      else if (keys.current.view.open !== null && keys.current.view.kind !== 'text') store.set({ open: null });
      else return store.clear();
      return true;
    },
  }), [acts, store]);

  const size = width >= 1400 ? 'wide' : width < 620 ? 'tiny' : width < 900 ? 'slim' : undefined;
  const none = !kept.has(kind) && !coming.length, KindOf = KINDS[kind];
  return (
    <div ref={root} className="prompts-page" data-size={size}>
      <KindWords now={kind} found={found} kept={(one) => kept.has(one)} controls={body} onGo={(one) => store.go(one)} />
      <NoticeLine still={resizing} onMoved={() => wall.current?.moved()}>
        {offline || <PageNotice shell={shell} state={state} onRetry={() => data.retry()} openTab={openTab} />}
      </NoticeLine>
      <div key={kind} ref={lift.ref} id={body} className="prompts-body" role="tabpanel" aria-label={`${KIND_NAMES[kind]}提示词`}>
        {width === 0 || state.status === 'loading' ? null : state.status !== 'ready' ? (
          <Unread offline={state.status === 'offline'} message={state.message} again={() => data.again()} />
        ) : none ? (
          <Blank kind={kind} width={width} tier={tier} manual={state.manual && !state.unset} />
        ) : !shown.length && !coming.length ? (
          <EmptyState icon="search" title={noneTitle(kind, view.q)} note={elsewhere(kind, found)} />
        ) : (
          <KindOf ref={wall} asked={JSON.stringify([view.q, view.starred, view.models[kind]])} place={`prompts/${kind}`} resume={lift.resume}
            {...{ prompts, shelves, coming, width, high, tier, terms, resizing, acts }} />
        )}
      </div>
      <SaidLine />
    </div>
  );
}

const noneTitle = (kind: PromptKind, q: string) => (q.trim() ? `没有包含「${q.trim()}」的${KIND_NAMES[kind]}提示词` : `没有符合条件的${KIND_NAMES[kind]}提示词`);

/** 这一类没搜到，别的类里有：说一声 */
function elsewhere(kind: PromptKind, found: Record<PromptKind, readonly Prompt[]>): string {
  const some = PROMPT_KINDS.filter((one) => one !== kind && found[one].length);
  return some.length ? `${some.map((one) => `「${KIND_NAMES[one]}」中有 ${found[one].length} 条`).join('，')}。` : '请更换关键词，或减少筛选条件。';
}

function Unread({ offline, message, again }: { offline: boolean; message: string | null; again(): void }) {
  return (
    <div role="status" data-offline={offline ? '' : undefined}>
      <EmptyState icon="alert" title={offline ? '无法连接后台' : '无法读取提示词'} note={(offline ? '后台恢复后会自动重新连接。' : message) ?? undefined}>
        <Button size="sm" onClick={again}>
          重试
        </Button>
      </EmptyState>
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

/** 换到另一类：从最上面看起，新的一面从那一边淡进来。resume：一打开这一页就看着的那一类，接着上回看到的地方；fresh：这一面刚摆上，去一组直接到，不滑 */
function useLift(kind: PromptKind) {
  const ref = useRef<HTMLDivElement>(null), was = useRef(kind), first = useRef<PromptKind | null>(kind), fresh = useRef(true);
  if (first.current !== kind) first.current = null;
  useLayoutEffect(() => {
    const by = PROMPT_KINDS.indexOf(kind) - PROMPT_KINDS.indexOf(was.current);
    was.current = kind;
    if (!by) return;
    fresh.current = true;
    scrollParent(ref.current)?.scrollTo(0, 0);
    const from = { opacity: 0, transform: `translateX(${Math.sign(by) * px('--prompt-lift')}px)` };
    animate(ref.current!, [from, { opacity: 1, transform: 'none' }], { duration: tokenMs('--t-control'), easing: tokenText('--ease-out') });
  }, [kind]);
  return useMemo(() => ({ ref, fresh, get resume() { return first.current !== null; } }), []);
}
