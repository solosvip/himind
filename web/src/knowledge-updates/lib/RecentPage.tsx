// 最近更新：右边一栏一回一回，点中的那一回展开写着更新了哪几个主题、补了什么；左边的知识树只亮这几处。
import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { KnowledgeChange, KnowledgeTree, Recent, Update, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { changeKnowledge } from '../../knowledge';
import { AskBox, KnowledgeTreeView, useAskPlace, type RecentFocus, type Target } from '../../knowledge-tree';
import { Button, EmptyState, showToast } from '../../parts';
import { dateText } from '../../shared';
import { sourceById } from '../../sources';
import { LeafMark } from '../../strands';
import { Drop } from './Drop';
import { pickBranch } from './PlacePanel';
import { broughtBy, byTopic, chains, dayOf, movable, titleOf } from './recent';
import './recent.css';

export interface RecentPageProps {
  shell: WindowShell;
  recent: Recent;
  tree: KnowledgeTree;
  now: string;
  onMore(): void;
  onOpen(target: Target): void;
  onOpenTopic(id: string): void;
  topicPeek(id: string): ReactNode;
}

/** 树上给这一屏几回的名字留地方；窗口很高时一屏能看到的多几回 */
const ON_SCREEN = { rows: 6, tallRows: 9, tall: 1100 };

/** 点中的这一回，树上要亮什么、给哪几回留名字的地方 */
function focusOf(tree: KnowledgeTree, rows: readonly Update[], current: Update): RecentFocus {
  const shown = rows.slice(0, window.innerHeight > ON_SCREEN.tall ? ON_SCREEN.tallRows : ON_SCREEN.rows);
  const all = (shown.includes(current) ? shown : [...shown, current]).map((row) => chains(tree.trunks, row));
  return { id: current.id, lit: chains(tree.trunks, current), all, day: current.item ? dayOf(current.item.savedAt) : undefined };
}

/** 谁带来的、哪天更新的 */
function From({ update, now }: { update: Update; now: string }) {
  const source = update.item ? sourceById(update.item.source) : undefined;
  const plain = update.entry ? 'doc' : 'checkCircle';
  return (
    <span className="kb-feed-from">
      <Icon name={update.by === 'user' ? 'pencil' : (source?.icon ?? plain)} size="sm" />
      <span>{broughtBy(update, source?.name)}</span>
      <time>{dateText(new Date(update.at), new Date(now))}</time>
    </span>
  );
}

export function RecentPage(props: RecentPageProps) {
  if (props.recent.rows.length) return <Feed {...props} />;
  return <EmptyState icon="clock" title="还没有更新记录" note="知识库的主题有新内容时，会在这里逐条记录。" />;
}

/** 至少有一回时 */
function Feed({ shell, recent, tree, now, onMore, onOpen, onOpenTopic, topicPeek }: RecentPageProps) {
  const [picked, setPicked] = useState<string | null>(null);
  const current = recent.rows.find((row) => row.id === picked) ?? recent.rows[0]!;
  const focus = useMemo(() => focusOf(tree, recent.rows, current), [tree, recent.rows, current]);
  const ask = useAskPlace();
  const tail = useRef<HTMLDivElement>(null);
  const short = recent.rows.length < recent.total;
  useEffect(() => {
    const end = tail.current;
    if (!end || !short) return;
    const watch = new IntersectionObserver((seen) => seen.some((one) => one.isIntersecting) && onMore());
    watch.observe(end);
    return () => watch.disconnect();
  }, [short, recent.rows.length, onMore]);

  const change = async (what: KnowledgeChange, failed: string) => {
    const result = await changeKnowledge(shell, what);
    if (!result.ok) return showToast(result.reason === 'offline' ? `无法连接后台，${failed}` : `${failed}：${result.message}`, { icon: 'alert' });
    if (result.value.kept?.length) showToast('之后改过的内容保持不变', { icon: null });
  };
  const move = (update: Update, at: HTMLElement) => {
    const topic = movable(update);
    if (topic) pickBranch(shell, at, topic.path, (to) => void change({ op: 'move', ids: [topic.id], to: to.id }, '移动失败'));
  };

  return (
    <div className="kb-rc" ref={ask.page}>
      <div className="kb-rc-tree" ref={ask.tree}>
        <KnowledgeTreeView tree={tree} now={now} onOpen={onOpen} topicPeek={topicPeek} recent={focus} />
      </div>
      {ask.place && <AskBox {...ask.place} />}
      <aside className="kb-rc-side" aria-label="最近更新">
        <ol className="kb-feed">
          {recent.rows.map((update) => {
            const on = update.id === current.id;
            return (
              <li key={update.id} data-on={on || undefined} data-undone={update.undoneAt ? '' : undefined}>
                <button type="button" className="kb-feed-it part-focus" aria-expanded={on} onClick={() => setPicked(update.id)}>
                  <From update={update} now={now} />
                  <span className="kb-feed-tx">{titleOf(update)}</span>
                </button>
                {on && (
                  <>
                    <ul>
                      {byTopic(update.did).map(({ topic, lines }) => (
                        <li key={topic.id}>
                          <button type="button" className="part-focus" onClick={() => onOpenTopic(topic.id)}>
                            <LeafMark className="kb-feed-leaf" />
                            <span>
                              <b>{topic.name}</b>
                              {lines.map((line, i) => (
                                <span key={i}>{line}</span>
                              ))}
                            </span>
                          </button>
                        </li>
                      ))}
                    </ul>
                    <footer>
                      {movable(update) && (
                        <Button onClick={(event) => move(update, event.currentTarget)}>
                          移动到
                        </Button>
                      )}
                      {update.canUndo && (
                        <Button onClick={() => void change({ op: 'undo', turn: update.id }, '撤回失败')}>
                          撤回
                        </Button>
                      )}
                      {update.undoneAt && <span>已撤回</span>}
                    </footer>
                  </>
                )}
              </li>
            );
          })}
        </ol>
        {short && <div ref={tail} />}
      </aside>
      <Drop play={current.id} />
    </div>
  );
}
