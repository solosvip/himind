// GitHub 的首页（GitHub这条线第 11 张，2026-12-25 用户定：HiGitHub 有的整套搬来）：大输入框、分类条、按月的时间轴、会随结果变大的封面墙。
// 「全部」、一个分类、「尚未归类」三种页都是它，换分类时不重新装：输入框里的字、滚到哪都还在。
// 找、数、分堆在 homeFeed.ts、derive.ts 里算；这里只摆，和把点的、按的交出去。选中、多选、菜单、详情沿用外壳那一套。
import { useEffect, useMemo, useRef, useState, type MouseEvent, type ReactNode, type Ref } from 'react';
import { useBarYield } from '../../assistant';
import type { Category, Item, WindowShell } from '../../bridge';
import { categoryPath, shownCategories } from '../../categories';
import type { InboxHandle } from '../../inbox';
import type { ItemListHandle, PickHow, RowActions } from '../../item-list';
import { Keycap, scrollParent, showToast, tokenPx, useNow } from '../../parts';
import { homesOf, type HomeView } from './derive';
import { CategoryStrip, type Kind } from './CategoryStrip';
import { HomeEmpty } from './HomeEmpty';
import { focusHomeFinder, HomeFinder } from './HomeFinder';
import { HomeIncoming } from './HomeIncoming';
import { HomeNotice } from './HomeNotice';
import { HomeStart, type PickModelFor } from './HomeStart';
import { HomeTile } from './HomeTile';
import { HomeTimeline, type MonthSpan, type TimelineHandle } from './HomeTimeline';
import { HomeWall } from './HomeWall';
import type { HomeFeed } from './homeFeed';
import { useIncoming } from './incoming';
import { sameProject } from './link';
import { monthKey, monthsCue, parseTimeCue } from './timeCue';
import { useStart } from './useStart';
import './projectHome.css';

export interface ProjectHomeProps {
  shell: WindowShell;
  feed: HomeFeed;
  /** 分类：GitHub 自己那一套 */
  categories: readonly Category[];
  semantic: boolean;
  /** 收件箱的名单：正在收的项目在里面，贴的网址也加进去 */
  inbox: InboxHandle;
  selectedId: number | null;
  picked?: ReadonlySet<number> | null;
  quiet?: boolean;
  onOpen(item: Item, how: PickHow): void;
  /** ↓ 从输入框到墙上：选中第一个 */
  onSelect(id: number): void;
  actions: RowActions;
  onMenu(item: Item, at: { x: number; y: number }, ring: HTMLElement | undefined): void;
  onCategory(kind: Kind): void;
  onViewing(id: number): void;
  /** 到设置的哪一页 */
  onSettings(tab: string): void;
  /** 墙上面的一行：一个分类里「找出可能属于这里的」 */
  header?: ReactNode;
  /** 这个分类里还没有的，空着时说什么 */
  emptyCategory?: ReactNode;
  /** 去设置的「GitHub 星标」 */
  onStars(): void;
  /** 当场给一样功能选模型，不离开这一页 */
  onPickModel: PickModelFor;
  /** 这一栏多宽（侧栏、详情开合变完以后的） */
  width: number;
  place: string;
  ref?: Ref<ItemListHandle>;
}

export function ProjectHome(props: ProjectHomeProps) {
  const { shell, feed, categories, inbox, selectedId, picked, quiet, actions, onOpen, onMenu, onCategory } = props;
  const { data, scope } = feed;
  const view = feed.view();
  const now = useNow(60_000);
  const root = useRef<HTMLDivElement>(null);
  const timeline = useRef<TimelineHandle>(null);
  const [peek, setPeek] = useState<Kind>(null);
  const width = Math.max(0, props.width - useGutter(root) - 2 * tokenPx('--row-x'));
  useEffect(() => data.setCategories(categories), [data, categories]);
  useEffect(() => data.setSemantic(props.semantic), [data, props.semantic]);

  const { facts, query } = data.state;
  const kind: Kind = scope.category ?? null;
  const chosen = typeof kind === 'number' ? categories.find((one) => one.id === kind) : undefined;
  const byId = useMemo(() => new Map(categories.map((one) => [one.id, one])), [categories]);

  // 手动拖了时间，就以拖的为准，把句子里说的时间拿掉
  const setSpan = (span: MonthSpan | null) => {
    const { cue, rest } = parseTimeCue(query.text, new Date());
    data.setQuery({ range: span && monthsCue(span[0], span[1]), ...(cue ? { text: rest } : {}) });
  };
  const clear = () => data.setQuery({ text: '', range: null, weakOpen: false });
  const reset = () => {
    clear();
    if (kind !== null) onCategory(null);
  };

  const [first, last] = useMemo(() => monthsShown(view), [view.months]);
  const selected: MonthSpan | null = view.time && [Math.max(first, monthKey(view.time.from)), Math.min(last, monthKey(view.time.to))];
  // 停在一个分类上：时间轴先亮出这一类是哪些月份收的
  const lit = useMemo(() => {
    if (peek === null) return view.lit;
    const months = new Map<number, number>();
    for (const item of view.primary) {
      if (homesOf(item, byId).includes(peek)) months.set(monthKey(item.savedAt), (months.get(monthKey(item.savedAt)) ?? 0) + 1);
    }
    return months;
  }, [peek, view, byId]);

  const [focused, setFocused] = useState(false);
  const top = view.items[0];
  const empty = view.groups.length === 0;
  // 那条按键提示和底下的框是同一个地方：在这儿打字时框让开
  const hinting = focused && query.text !== '' && top !== undefined;
  useBarYield(hinting);
  const link = view.address?.project ?? null;
  /** 一个都没收过：没有东西可分、可挑，只留输入框和怎么开始 */
  const none = view.months.size === 0 && !scope.filter && data.core.state.status === 'ready';
  const guide = useStart(shell, none);
  /** 第一次收星标的那一块：正在找、贴着网址、在一个分类里时让开 */
  const start = !view.narrowed && !link && kind === null && !scope.filter ? guide.start : null;
  const pickModel: PickModelFor = (feature, at, onPicked) => props.onPickModel(feature, at, () => (data.refresh(), onPicked?.()));
  const visit = (item: Item) => shell.openLink(item.url);
  const incoming = useIncoming(inbox.links, (one) => data.core.state.items.some((item) => sameProject(item, one)));
  const showsIncoming = !view.narrowed && incoming.length > 0 && width > 0;
  /** 收贴的这个项目：字清掉、回到全部，看得见最上面占着位置的那一块 */
  const add = async (url: string) => {
    const result = await inbox.add(url);
    if (!result.ok) return void showToast(`未能收藏：${result.message}`, { icon: 'alert' });
    reset();
    requestAnimationFrame(() => scrollParent(root.current)?.scrollTo({ top: 0 }));
  };
  const toWall = () => {
    if (!top) return;
    (document.activeElement as HTMLElement | null)?.blur();
    props.onSelect(top.id);
  };

  return (
    <div ref={root} className="project-home">
      <HomeFinder
        text={query.text}
        onText={(text) => data.setQuery({ text, weakOpen: false })}
        time={view.time}
        onClearTime={() => setSpan(null)}
        clearable={view.narrowed || query.text.length > 0}
        onClear={reset}
        count={view.count}
        total={view.total}
        narrowed={view.narrowed}
        onDown={toWall}
        onEnter={() => (top ? onOpen(top, 'one') : link && void add(link.url))}
        onVisit={() => (top ? visit(top) : link && shell.openLink(link.url))}
        onFocus={setFocused}
      />
      {start && <HomeStart {...{ shell, start, facts, now }} handle={guide} onPickModel={pickModel} onStars={props.onStars} />}
      {!none && (
        <CategoryStrip categories={categories} counts={view.counts} all={view.countAll} used={view.used} selected={kind}
          onSelect={onCategory} onPeek={setPeek} />
      )}
      {!none && width > 0 && <HomeTimeline ref={timeline} {...{ first, last, width, lit, selected }} months={view.months} onSelect={setSpan} />}
      {!view.narrowed && <HomeNotice shell={shell} facts={facts} onSettings={props.onSettings} onPickModel={pickModel} guided={start !== null} />}
      {showsIncoming && <HomeIncoming list={incoming} {...{ inbox, width, now }} onVisit={(url) => shell.openLink(url)} />}
      {!empty && props.header && <div className="home-header">{props.header}</div>}
      {empty && !showsIncoming && !(none && !link && (start || !guide.ready)) && (
        <HomeEmpty
          emptyCategory={props.emptyCategory}
          feed={feed}
          view={view}
          going={link ? incoming.find((one) => one.link.url.toLowerCase() === link.url.toLowerCase()) : undefined}
          categoryName={kind === 'none' ? '尚未归类' : chosen ? categoryPath(chosen, categories) : null}
          onAnyTime={() => setSpan(null)}
          onAnyCategory={() => onCategory(null)}
          onAnyText={() => data.setQuery({ text: view.time?.said ?? '' })}
          onReset={reset}
          onVisit={(url) => shell.openLink(url)}
          onAdd={(url) => void add(url)}
          onStars={props.onStars}
        />
      )}
      <div hidden={empty} onPointerLeave={() => timeline.current?.mark(null)}>
        <HomeWall
          ref={props.ref}
          groups={view.groups}
          width={width}
          asked={`${query.text}|${view.time?.label ?? ''}|${kind}|${scope.filter ?? ''}`}
          place={props.place}
          selected={selectedId}
          stays={(id) => data.core.state.items.some((item) => item.id === id)}
          onView={props.onViewing}
          onFold={() => data.setQuery({ weakOpen: !query.weakOpen })}
          onAct={() => void data.shelve()}
          onTop={() => void focusHomeFinder()}
          renderTile={(item, box, { key, index, leaving }) => {
            const on = picked ? picked.has(item.id) : item.id === selectedId;
            return (
              <HomeTile
                key={key}
                {...{ item, box, now, actions, leaving }}
                facts={facts.get(item.id)}
                hit={view.hits?.get(item.id)}
                category={shownCategories(item.categories, categories)[0]}
                dim={peek !== null && kind === null && !homesOf(item, byId).includes(peek)}
                onOpen={() => onOpen(item, 'one')}
                onVisit={() => visit(item)}
                row={{
                  'data-item-id': item.id,
                  'aria-posinset': index + 1,
                  'aria-setsize': view.items.length,
                  selected: on && !leaving && (quiet ? 'quiet' : true),
                  onPointerEnter: () => timeline.current?.mark(monthKey(item.savedAt)),
                  onMouseDown: (event: MouseEvent) => event.shiftKey && event.preventDefault(),
                  onClick: (event: MouseEvent) => onOpen(item, event.metaKey ? 'toggle' : event.shiftKey ? 'range' : 'one'),
                  onContextMenu: (event: MouseEvent<HTMLElement>) => {
                    event.preventDefault();
                    onMenu(item, { x: event.clientX, y: event.clientY }, on ? undefined : event.currentTarget);
                  },
                }}
              />
            );
          }}
        />
      </div>
      {hinting && <Hints key={query.text} />}
    </div>
  );
}

/** 从哪个月画到哪个月：至少两年，收得少的也不会画成几大块 */
function monthsShown({ months }: HomeView): [number, number] {
  const last = Math.max(monthKey(new Date()), ...months.keys());
  return [Math.min(last - 23, ...months.keys()), last];
}

/** 滚动条占掉多宽（系统设成一直显示滚动条时才有） */
function useGutter(root: React.RefObject<HTMLElement | null>): number {
  const [gutter, setGutter] = useState(0);
  useEffect(() => {
    const area = scrollParent(root.current);
    if (!area) return;
    const look = () => setGutter(area.offsetWidth - area.clientWidth);
    look();
    const resized = new ResizeObserver(look);
    resized.observe(area);
    return () => resized.disconnect();
  }, [root]);
  return gutter;
}

/** 打着字时底下浮一条：接着能按什么。停手几秒自己退下去，再打字又出来 */
const Hints = () => (
  <div className="home-hints" aria-hidden="true">
    <span>
      <Keycap>↓</Keycap>在墙上选择
    </span>
    <span>
      <Keycap>↩</Keycap>打开第一个
    </span>
    <span>
      <Keycap>⌘↩</Keycap>在 GitHub 上打开
    </span>
  </div>
);
