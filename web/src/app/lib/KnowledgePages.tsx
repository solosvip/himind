// 知识库那几页：照现在在哪一页画哪一页，数据没到、没要到、还没有内容时各写一句。
import { useLayoutEffect, useMemo, type MouseEvent, type ReactNode } from 'react';
import { openBar } from '../../assistant';
import type { FoundEntry, Ref, SourceItem, WindowShell } from '../../bridge';
import { homeOf, useBranch, useDirections, useEntry, useFind, useOriginal, useRecent, useTopic, useTopicIf, useTree, useWaiting } from '../../knowledge';
import { useEdited } from '../../edits';
import { FindPage } from '../../knowledge-find';
import { KnowledgeTreeView, LimbView, type Target } from '../../knowledge-tree';
import { EntrySheet, EntryTools, Failed, firstQuote, LibraryPage, ListTools, markSource, reachable } from '../../library';
import { RecentPage, WaitingPage } from '../../knowledge-updates';
import { KB, kbPage, navGo, navReplace, navReturn, ORIGINAL, pageKey, searchPage, type Page } from '../../nav';
import { CapButton, Capsule, EmptyState } from '../../parts';
import { openSaveToLibrary } from '../../save-to-library';
import { BLANK, NO_QUERY, writeQuery } from '../../search';
import { ALL_SOURCES } from '../../sources';
import { openNodeMenu, readOriginal, openRename, openTopic, OriginalView, TopicPeek, TopicTools, TopicView } from '../../topic-page';
import { dropWalk } from '../../walk';
import { BlankTree } from './BlankTree';
import { openRef } from './openRef';

/** 让 page 那一页打开 id 这一条 */
type Reach = (page: string, id: number) => void;

/** 点来源、原话：去那条收藏所在的来源页打开它，那一句标出来；工具栏有「‹」回到原来那一页 */
const toItem = (reach: Reach, go: (page: Page) => void = navGo) => (item: SourceItem, quote?: string) => {
  markSource(item.id!, quote);
  const page = { source: item.source, path: [] };
  reach(pageKey(page), item.id!);
  go(page);
};

/** 照现在的说明把这一份重新拆一回：开「存到知识库」那个小窗，只勾着它那个方向 */
const resplit = (item: SourceItem, direction: string) =>
  openSaveToLibrary([{ source: item.source, sourceId: item.sourceId, trashed: false, lead: item.title || item.author }], direction);

/** 树上、名单里点一下：走进那一处 */
const open = (target: Target) => navGo(kbPage([target.kind, target.id]));
const openEntry = (id: string) => navGo(kbPage(['entry', id]));
/** 找到的一份：没有自己一页的，去它长进的主题、点中它那一句 */
export const openFound = (entry: FoundEntry) => {
  const home = homeOf(entry);
  if (home) openTopic(home.id, entry.id);
  else openEntry(entry.id);
};
const menuOn = (shell: WindowShell) => (node: Ref, event: MouseEvent<HTMLElement>) => openNodeMenu(shell, node, event);

/** 走进来不接走动过渡的（没要到、还没有内容）：旧页留着等走过来的那张画马上撤掉 */
function Plain({ children }: { children: ReactNode }) {
  useLayoutEffect(dropWalk, []);
  return children;
}

function TreePage({ shell, items }: { shell: WindowShell; items: string }) {
  const { tree, again } = useTree(shell);
  // 「现在」跟着数据走：数据没变就不重排
  const now = useMemo(() => new Date().toISOString(), [tree]);
  if (tree.phase === 'loading') return null;
  if (tree.phase === 'failed') {
    return (
      <Plain>
        <Failed offline={tree.offline} message={tree.message} again={again} />
      </Plain>
    );
  }
  if (!tree.value.totals.topics) {
    return (
      <Plain>
        <BlankTree shell={shell} tree={tree.value} items={items} />
      </Plain>
    );
  }
  return <KnowledgeTreeView tree={tree.value} now={now} onOpen={open} onMenu={menuOn(shell)} topicPeek={(id) => <TopicPeek shell={shell} id={id} />} />;
}

/** 一个主干、分支、下级分支 */
function LevelPage({ shell, id }: { shell: WindowShell; id: string }) {
  const { branch, again } = useBranch(shell, id);
  const now = useMemo(() => new Date().toISOString(), [branch]);
  if (branch.phase === 'loading') return null;
  if (branch.phase === 'failed') {
    return (
      <Plain>
        <Failed title="无法打开这个分支" offline={branch.offline} message={branch.message} again={again} />
      </Plain>
    );
  }
  if (!branch.value.groups.some((group) => group.topics)) {
    return (
      <Plain>
        <EmptyState icon="book" title={`「${branch.value.node.name}」下还没有主题`} />
      </Plain>
    );
  }
  return <LimbView key={id} page={branch.value} now={now} onOpen={open} onMenu={menuOn(shell)} />;
}

/** 一个主题 */
function TopicPage({ shell, id, reach }: { shell: WindowShell; id: string; reach: Reach }) {
  const { topic, again } = useTopic(shell, id), edited = useEdited(shell, id, (item, quote) => openRef(shell, reach, item, quote));
  const now = useMemo(() => new Date().toISOString(), [topic]);
  if (topic.phase === 'loading') return null;
  if (topic.phase === 'failed') {
    return (
      <Plain>
        <Failed title="无法打开这个主题" offline={topic.offline} message={topic.message} again={again} />
      </Plain>
    );
  }
  return (
    <TopicView
      key={id}
      shell={shell}
      topic={topic.value}
      now={now}
      edited={edited}
      onOpenTopic={(next) => navGo(kbPage(['topic', next]))}
      onOpenItem={toItem(reach)}
      onOpenOriginal={(key, claim) => readOriginal(key, id, claim)}
      onOpenEntry={openEntry}
      onOpenUrl={(url) => shell.openLink(url)}
    />
  );
}

/** 一条收藏的原文，哪句能信。左边列的是从哪个主题点进来的那些来源；那个主题没了，只列它自己 */
function OriginalPage({ shell, item, topicId, reach }: { shell: WindowShell; item: string; topicId: string | undefined; reach: Reach }) {
  const { original, again } = useOriginal(shell, item);
  const topic = useTopicIf(shell, topicId);
  const now = useMemo(() => new Date().toISOString(), [original]);
  if (original.phase === 'loading' || topic?.phase === 'loading') return null;
  if (original.phase === 'failed') return <Failed title="无法打开这条收藏的原文" offline={original.offline} message={original.message} again={again} />;
  return (
    <OriginalView
      key={`${item} ${topicId}`}
      original={original.value}
      topic={topic?.phase === 'ready' ? topic.value : null}
      now={now}
      onBack={() => topicId && navReturn(kbPage(['topic', topicId]))}
      onOpenTopic={openTopic}
      onOpenOriginal={(key) => readOriginal(key, topicId)}
      onOpenItem={toItem(reach)}
      onOpenEntry={openEntry}
      onOpenUrl={(url) => shell.openLink(url)}
    />
  );
}

/** 待归类 */
function Waiting({ shell, reach, onPeek }: { shell: WindowShell; reach: Reach; onPeek(on: boolean): void }) {
  const { held, again, more } = useWaiting(shell);
  if (!held || held.phase === 'loading') return null;
  if (held.phase === 'failed') return <Failed offline={held.offline} message={held.message} again={again} />;
  return <WaitingPage shell={shell} waiting={held.value} onMore={more} onOpenItem={toItem(reach)} onOpen={open} onPeek={onPeek} />;
}

/** 最近更新：右边一回一回，左边知识树跟着亮 */
function Updates({ shell }: { shell: WindowShell }) {
  const { held, again, more } = useRecent(shell);
  const { tree, again: retree } = useTree(shell);
  const now = useMemo(() => new Date().toISOString(), [tree, held]);
  if (tree.phase === 'failed') return <Failed offline={tree.offline} message={tree.message} again={retree} />;
  if (held?.phase === 'failed') return <Failed offline={held.offline} message={held.message} again={again} />;
  if (tree.phase === 'loading' || !held || held.phase === 'loading') return null;
  const topic = (id: string) => navGo(kbPage(['topic', id]));
  const peek = (id: string) => <TopicPeek shell={shell} id={id} />;
  return <RecentPage shell={shell} recent={held.value} tree={tree.value} now={now} onMore={more} onOpen={open} onOpenTopic={topic} topicPeek={peek} />;
}

/** 在知识库里找到的：右边一组一组，左边知识树只亮找到的 */
function Found({ shell, q }: { shell: WindowShell; q: string }) {
  const { found, again } = useFind(shell, q);
  const { tree } = useTree(shell);
  const now = useMemo(() => new Date().toISOString(), [tree]);
  const grown = tree.phase === 'ready' && tree.value.totals.topics > 0 ? tree.value : null;
  return (
    <FindPage
      q={q}
      found={found}
      tree={tree.phase === 'loading' ? undefined : grown}
      now={now}
      failed={found.phase === 'failed' && <Failed offline={found.offline} message={found.message} again={again} />}
      onOpen={open}
      onOpenEntry={openFound}
      onSearchAll={() => navGo(searchPage(ALL_SOURCES.id, writeQuery({ ...NO_QUERY, q })))}
      topicPeek={(id) => <TopicPeek shell={shell} id={id} />}
    />
  );
}

/** 一个方向的列表。拆出来的都长在知识树上的那一样不单列（列着的时候，设置里又把「沉淀到知识树」打开了）：换成知识树 */
function List({ shell, id }: { shell: WindowShell; id: string }) {
  const { directions } = useDirections(shell);
  const grown = directions?.phase === 'ready' && directions.value.directions.some((one) => one.id === id && one.onTree);
  useLayoutEffect(() => {
    if (grown) navReplace(kbPage());
  }, [grown]);
  return grown ? null : <LibraryPage shell={shell} id={id} />;
}

/** 一个条目。没有自己一页的那一样换成别的页：它长进的主题；一句都没长上去的去那条收藏，标出它的原话。收藏也没了，才在这里看 */
function OneEntry({ shell, id, reach }: { shell: WindowShell; id: string; reach: Reach }) {
  const { entry } = useEntry(shell, id);
  const page = entry.phase === 'ready' && entry.value.direction.onTree ? entry.value : null;
  const away = page !== null && (homeOf(page) !== undefined || reachable(page.item));
  useLayoutEffect(() => {
    if (!away) return;
    const home = homeOf(page!);
    if (home) openTopic(home.id, id, { replace: true });
    else toItem(reach, navReplace)(page!.item, firstQuote(page!));
  }, [away, id]);
  return away ? null : <EntrySheet shell={shell} id={id} onOpenItem={toItem(reach)} onResplit={resplit} />;
}

export function KnowledgePages({ shell, path, reach, items, onPeek }: {
  shell: WindowShell;
  path: readonly string[];
  reach: Reach;
  /** 收藏的列表在哪个来源：树还空着时「前往收藏」去那里 */
  items: string;
  /** 拖着待归类里的一页时，收着的侧栏浮出来 */
  onPeek(on: boolean): void;
}) {
  const [kind, id] = path;
  if (kind === 'topic' && id) return <TopicPage shell={shell} id={id} reach={reach} />;
  if (kind === ORIGINAL && id) return <OriginalPage shell={shell} item={id} topicId={path[2]} reach={reach} />;
  if (kind === 'waiting') return <Waiting shell={shell} reach={reach} onPeek={onPeek} />;
  if (kind === 'recent') return <Updates shell={shell} />;
  if (kind === 'find' && id) return <Found shell={shell} q={id} />;
  if (kind === 'list' && id) return <List shell={shell} id={id} />;
  if (kind === 'entry' && id) return <OneEntry shell={shell} id={id} reach={reach} />;
  return kind === 'node' && id ? <LevelPage shell={shell} id={id} /> : <TreePage shell={shell} items={items} />;
}

const askHere = () => openBar({ ...BLANK, source: KB });

/** 主干、分支那一页工具栏右边：改名、放大镜 */
function LevelTools({ shell, id }: { shell: WindowShell; id: string }) {
  const { branch } = useBranch(shell, id);
  if (branch.phase !== 'ready') return null;
  const { node } = branch.value;
  return (
    <Capsule>
      <CapButton icon="pencil" label="改名" aria-haspopup="dialog" onClick={(event) => openRename(shell, event.currentTarget, node, { align: 'end' })} />
      <CapButton icon="search" label="在知识库中搜索" onClick={askHere} />
    </Capsule>
  );
}

/** 工具栏右边那一组：主题页是星标和更多，条目页前面还有上一条下一条，主干、分支是改名和放大镜；别的页是放大镜（打开底下的框），列表页前面还有挑和找。树那一页自己空着、没要到时放大镜不出 */
export function KbTools({ shell, path }: { shell: WindowShell; path: readonly string[] }) {
  const { tree } = useTree(shell);
  const blank = !path[0] && (tree.phase === 'failed' || (tree.phase === 'ready' && !tree.value.totals.topics));
  if (path[0] === 'topic' && path[1]) return <TopicTools shell={shell} id={path[1]} />;
  if (path[0] === 'entry' && path[1]) return <EntryTools shell={shell} id={path[1]} onResplit={resplit} />;
  if (path[0] === 'node' && path[1]) return <LevelTools shell={shell} id={path[1]} />;
  return (
    <>
      {path[0] === 'list' && path[1] && <ListTools shell={shell} id={path[1]} />}
      {!blank && (
        <Capsule>
          <CapButton icon="search" label="在知识库中搜索" onClick={askHere} />
        </Capsule>
      )}
    </>
  );
}
