// 页面用的那一层：一扇窗口里同一份数据只要一回。
import { useSyncExternalStore } from 'react';
import type {
  Changed, Directions, Entry, EntryRow, IdeaState, KnowledgeBranch, KnowledgeChange, KnowledgeTree, Original, Result, Topic, TreeNode, WindowShell,
} from '../../bridge';
import { pangu } from '../../shared';
import { createAsk, type Ask, type Asked } from './asked';
import { atOnce } from './atOnce';
import { createPages, type Listing, type Pages } from './entryPages';
import { isUndone, noteChange, wordsOf, type Noted } from './undoChange';
import { refreshRecords, useWaiting, waitingCount } from './useRecords';
import { wholeBranch } from './wholeBranch';

interface Held {
  tree?: Ask<KnowledgeTree>;
  branches: Map<string, Ask<KnowledgeBranch>>;
  topics: Map<string, Ask<Topic>>;
  directions?: Ask<Directions>;
  /** 一个方向一份；选题未写、已写、已过时各一份 */
  lists: Map<string, Pages>;
  /** 每一条上回在列表里的前后两条：刚标成写过了、离开这张列表的，还照它换上一条、下一条 */
  beside: Map<string, Beside>;
  entries: Map<string, Ask<Entry>>;
  /** 几条收藏的原文，照收藏的 key 存 */
  originals: Map<string, Ask<Original>>;
}

/** 同一个方向里排在它前面、后面的那一条 */
interface Beside {
  prev?: string;
  next?: string;
}

const windows = new WeakMap<WindowShell, Held>();

function heldOf(shell: WindowShell): Held {
  const found = windows.get(shell);
  if (found) return found;
  const made: Held = { branches: new Map(), topics: new Map(), lists: new Map(), beside: new Map(), entries: new Map(), originals: new Map() };
  windows.set(shell, made);
  return made;
}

const treeOf = (shell: WindowShell): Ask<KnowledgeTree> => (heldOf(shell).tree ??= createAsk(shell, () => shell.knowledge.tree()));

function branchOf(shell: WindowShell, id: string): Ask<KnowledgeBranch> {
  const { branches } = heldOf(shell);
  const found = branches.get(id);
  if (found) return found;
  const made = createAsk(shell, () => wholeBranch(shell.knowledge, id));
  branches.set(id, made);
  return made;
}

function topicOf(shell: WindowShell, id: string): Ask<Topic> {
  const { topics } = heldOf(shell);
  const found = topics.get(id);
  if (found) return found;
  const made = createAsk(shell, () => shell.knowledge.topic(id));
  topics.set(id, made);
  return made;
}

const directionsOf = (shell: WindowShell): Ask<Directions> => (heldOf(shell).directions ??= createAsk(shell, () => shell.knowledge.directions()));

function listOf(shell: WindowShell, direction: string, grouped: boolean, state?: IdeaState): Pages {
  const { lists } = heldOf(shell);
  const key = `${direction} ${state ?? (grouped ? 'grouped' : '')}`;
  const found = lists.get(key);
  if (found) return found;
  const made = createPages(shell, (offset, group) => shell.knowledge.entries(direction, offset, group, state), grouped);
  lists.set(key, made);
  return made;
}

function entryOf(shell: WindowShell, id: string): Ask<Entry> {
  const { entries } = heldOf(shell);
  const found = entries.get(id);
  if (found) return found;
  const made = createAsk(shell, () => shell.knowledge.entry(id));
  entries.set(id, made);
  return made;
}

function originalOf(shell: WindowShell, key: string): Ask<Original> {
  const { originals } = heldOf(shell);
  const found = originals.get(key);
  if (found) return found;
  const made = createAsk(shell, () => shell.knowledge.original(key));
  originals.set(key, made);
  return made;
}

/** 整棵树 */
export function useTree(shell: WindowShell): { tree: Asked<KnowledgeTree>; again(): void } {
  const ask = treeOf(shell);
  return { tree: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

const nothing = () => () => {};

/** 一共几个主题（工具栏标题后面那个数）；active 是假的时候不去要 */
export function useTopicTotal(shell: WindowShell, active: boolean): number | undefined {
  const ask = active ? treeOf(shell) : null;
  return useSyncExternalStore(ask ? ask.subscribe : nothing, () => {
    const tree = ask?.get();
    return tree?.phase === 'ready' ? tree.value.totals.topics : undefined;
  });
}

/** 工具栏标题后面那个数：知识树是一共几个主题，一个方向的列表是拆出了几个条目（选题是正看着的 state 那一种），待归类是还有几项；别的页不写 */
export function useKbCount(shell: WindowShell, active: boolean, path: readonly string[], state: IdeaState): number | undefined {
  const [kind, id] = path;
  const topics = useTopicTotal(shell, active && !path.length);
  const { directions } = useDirections(shell, active && kind === 'list');
  const { held: waiting } = useWaiting(shell, active && kind === 'waiting');
  if (kind === 'waiting') return waiting?.phase === 'ready' ? waitingCount(waiting.value) : undefined;
  if (kind !== 'list') return topics;
  const one = directions?.phase === 'ready' ? directions.value.directions.find((it) => it.id === id) : undefined;
  return one?.ideas ? one.ideas[state] : one?.entries;
}

/** 不一定有主题的地方用（看原文的那一页、左栏）：没有主题时不去要 */
export function useTopicIf(shell: WindowShell, id: string | undefined): Asked<Topic> | undefined {
  const ask = id ? topicOf(shell, id) : null;
  return useSyncExternalStore(ask ? ask.subscribe : nothing, () => ask?.get());
}

/** 一条收藏的原文，长在树上的几句标在字上 */
export function useOriginal(shell: WindowShell, key: string): { original: Asked<Original>; again(): void } {
  const ask = originalOf(shell, key);
  return { original: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

/** 一个主干、分支、下级分支的页 */
export function useBranch(shell: WindowShell, id: string): { branch: Asked<KnowledgeBranch>; again(): void } {
  const ask = branchOf(shell, id);
  return { branch: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

/** 一个主题的页 */
export function useTopic(shell: WindowShell, id: string): { topic: Asked<Topic>; again(): void } {
  const ask = topicOf(shell, id);
  return { topic: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

/** 拆解方向（左栏一个方向一行、列表照它排）；active 是假的时候不去要 */
export function useDirections(shell: WindowShell, active = true): { directions: Asked<Directions> | undefined; again(): void } {
  const ask = active ? directionsOf(shell) : null;
  return { directions: useSyncExternalStore(ask ? ask.subscribe : nothing, () => ask?.get()), again: () => ask?.again() };
}

/** 一个方向下的条目；选题的带上要哪一种 */
export function useEntryList(shell: WindowShell, direction: string, grouped: boolean, state?: IdeaState): { list: Asked<Listing>; pages: Pages } {
  const pages = listOf(shell, direction, grouped, state);
  return { list: useSyncExternalStore(pages.subscribe, pages.get), pages };
}

/** 一个条目的页 */
export function useEntry(shell: WindowShell, id: string): { entry: Asked<Entry>; again(): void } {
  const ask = entryOf(shell, id);
  return { entry: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

/** 一个条目是哪个方向的（左栏那一行亮着用）；不在条目页时不去要 */
export function useEntryDirection(shell: WindowShell, id: string | undefined): string | undefined {
  const ask = id ? entryOf(shell, id) : null;
  const held = useSyncExternalStore(ask ? ask.subscribe : nothing, () => ask?.get());
  return held?.phase === 'ready' ? held.value.direction.id : undefined;
}

/** 同一个方向里排在它前面、后面的那一条（↑↓ 换着看），照列表要过的那些算；它刚离开那张列表的，照离开以前的。
    shows：列表上正挑着看哪些，只在这些里换；它自己不在里面（刚取消了星）也从它原来的地方接着走 */
export function neighbours(shell: WindowShell, direction: string, id: string, shows: (row: EntryRow) => boolean): Beside {
  const { lists, beside } = heldOf(shell);
  for (const [key, pages] of lists) {
    const list = key.startsWith(`${direction} `) ? pages.get() : undefined;
    if (list?.phase !== 'ready') continue;
    const rows = list.value.sections.flatMap((section) => section.rows).filter((row) => row.id === id || shows(row));
    const at = rows.findIndex((row) => row.id === id);
    if (at < 0) continue;
    const found = { prev: rows[at - 1]?.id, next: rows[at + 1]?.id };
    beside.set(id, found);
    return found;
  }
  return beside.get(id) ?? {};
}

/** 改一样东西。改成了把动到的主题重新要一次（后台随后也会说知识库变了），记下这一步好按 ⌘Z 撤；没改成原样交回原因 */
export async function changeKnowledge(shell: WindowShell, change: KnowledgeChange, how: Noted = {}): Promise<Result<Changed>> {
  // ⌘Z 已经撤了，原来那条提示条还没走，又点了它
  if (change.op === 'undo' && isUndone(change.turn)) return { ok: true, value: { turn: change.turn, topics: [], id: null, kept: null } };
  const held = heldOf(shell);
  const words = wordsOf(change, (id) => knownName(shell, id));
  const send = () => shell.knowledge.change(change);
  const done = 'id' in change ? await atOnce({ entry: held.entries.get(change.id), lists: [...held.lists.values()] }, change.id, change, send) : await send();
  if (!done.ok) return done;
  noteChange(change, done.value, words, (turn) => changeKnowledge(shell, { op: 'undo', turn }), how);
  refreshRecords(shell);
  for (const id of done.value.topics) held.topics.get(id)?.again();
  // 改的是条目：它那一页、摆着它的列表也重要一遍
  if ('id' in change) {
    held.entries.get(change.id)?.again();
    for (const pages of held.lists.values()) if (holds(pages.get(), change.id)) pages.again();
  }
  return done;
}

function holds(list: Asked<Listing>, id: string): boolean {
  return list.phase === 'ready' && list.value.sections.some((section) => section.rows.some((row) => row.id === id));
}

function inTree(nodes: readonly TreeNode[], id: string): string | undefined {
  for (const node of nodes) {
    if (node.id === id) return node.name;
    const below = node.topicList?.find((topic) => topic.id === id)?.name ?? inTree(node.children, id);
    if (below !== undefined) return below;
  }
  return undefined;
}

/** 已经要来的数据里，这个号叫什么（工具栏的标题、「返回 …」用）；还没见过的回 undefined */
export function knownName(shell: WindowShell, id: string): string | undefined {
  const { tree, branches, topics, entries, directions, originals } = heldOf(shell);
  const whose = originals.get(id)?.get();
  if (whose?.phase === 'ready') return pangu(`${whose.value.item.author || whose.value.item.title}的原文`);
  const read = entries.get(id)?.get();
  if (read?.phase === 'ready') return read.value.title;
  const named = directions?.get();
  const direction = named?.phase === 'ready' ? named.value.directions.find((one) => one.id === id) : undefined;
  if (direction) return direction.name;
  const open = topics.get(id)?.get();
  if (open?.phase === 'ready') return open.value.name;
  const whole = tree?.get();
  const found = whole?.phase === 'ready' ? inTree(whole.value.trunks, id) : undefined;
  if (found !== undefined) return found;
  const page = branches.get(id)?.get();
  return page?.phase === 'ready' ? page.value.node.name : undefined;
}
