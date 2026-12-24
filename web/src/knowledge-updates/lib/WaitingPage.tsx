// 待归类：没有合适的主题能收、条数又不够单独开一个的，先放在这里等你定。办完的留在原处，能撤销。
import { useEffect, useMemo, useRef, useState } from 'react';
import type { KnowledgeChange, SourceItem, Waiting, WaitingCell, WindowShell } from '../../bridge';
import { changeKnowledge, useTree } from '../../knowledge';
import type { Target } from '../../knowledge-tree';
import { Sheet } from '../../library';
import { EmptyState, showToast } from '../../parts';
import { pickBranch, pickTopic } from './PlacePanel';
import { branchNear, nearest } from './places';
import { grouped, keep, type Done } from './waiting';
import { WaitingRow, type RowActions } from './WaitingRow';
import './waiting.css';

export interface WaitingPageProps {
  shell: WindowShell;
  waiting: Waiting;
  /** 看到底了，接着要下一截 */
  onMore(): void;
  onOpenItem(item: SourceItem): void;
  /** 去树上那一处：像的主题，或者主干、分支 */
  onOpen(target: Target): void;
}

/** 最后一下是键盘还是鼠标（小面板开在页面外头，所以整个文档一起听） */
function useByKey() {
  const byKey = useRef(false);
  useEffect(() => {
    const key = () => (byKey.current = true);
    const pointer = () => (byKey.current = false);
    document.addEventListener('keydown', key, true);
    document.addEventListener('pointerdown', pointer, true);
    return () => {
      document.removeEventListener('keydown', key, true);
      document.removeEventListener('pointerdown', pointer, true);
    };
  }, []);
  return byKey;
}

export function WaitingPage({ shell, waiting, onMore, onOpenItem, onOpen }: WaitingPageProps) {
  const [done, setDone] = useState<ReadonlyMap<string, Done>>(new Map());
  const byKey = useByKey();
  const seen = useRef<readonly WaitingCell[]>([]);
  const rows = useMemo(() => (seen.current = keep(seen.current, waiting.rows, done)), [waiting.rows, done]);
  const trunks = new Map(waiting.trunks.map((trunk) => [trunk.id, trunk]));
  const { tree } = useTree(shell);
  const grown = tree.phase === 'ready' ? tree.value : null;
  const room = { trunks: grown?.trunks.length !== 0, topics: grown?.totals.topics !== 0 };
  const tail = useRef<HTMLDivElement>(null);
  const short = waiting.rows.length < waiting.total;
  useEffect(() => {
    const end = tail.current;
    if (!end || !short) return;
    const watch = new IntersectionObserver((seenNow) => seenNow.some((one) => one.isIntersecting) && onMore());
    watch.observe(end);
    return () => watch.disconnect();
  }, [short, waiting.rows.length, onMore]);

  const mark = (ids: readonly string[], entry: Done | null) =>
    setDone((was) => {
      const next = new Map(was);
      for (const id of ids) {
        if (entry) next.set(id, entry);
        else next.delete(id);
      }
      return next;
    });
  // 先记成办过的（后台回话前名单可能已经换了，不记着这几项就没了）；没成就摘掉、说一句
  const act = async (held: readonly WaitingCell[], change: KnowledgeChange, text: string, gone = false) => {
    const entry = { text, gone, byKey: byKey.current }, ids = held.map((row) => row.id);
    mark(ids, { ...entry, turn: '' });
    const result = await changeKnowledge(shell, change);
    if (result.ok) return mark(ids, { ...entry, turn: result.value.turn });
    mark(ids, null);
    showToast(result.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${result.message}`, { icon: 'alert' });
  };
  const actions: RowActions = {
    create: (row, at) =>
      pickBranch(shell, at, branchNear(nearest(row.near)), (to) =>
        void act([row], { op: 'place', id: row.id, to: to.id }, `已在「${to.name}」下新建主题`)),
    move: (row, at) => pickTopic(shell, at, (to) => void act([row], { op: 'place', id: row.id, to: to.id }, `已移到「${to.name}」`)),
    join: (row, topic) => void act([row], { op: 'place', id: row.id, to: topic.id }, `已归入「${topic.name}」`),
    drop: (row) => void act([row], { op: 'remove', id: row.id }, '已移出待归类，条目仍保留在知识库', true),
    trunk: (trunk) =>
      void act(rows.filter((row) => row.trunk === trunk.id), { op: 'accept', id: trunk.id, name: trunk.name }, `已新增主干「${trunk.name}」，稍后重新归类`),
    undo: async (entry) => {
      const result = await changeKnowledge(shell, { op: 'undo', turn: entry.turn });
      if (result.ok) return mark([...done].filter(([, one]) => one.turn === entry.turn).map(([id]) => id), null);
      showToast(result.reason === 'offline' ? '无法连接后台，未能撤销' : `撤销失败：${result.message}`, { icon: 'alert' });
    },
    openItem: onOpenItem,
    open: onOpen,
  };

  if (!rows.length) return <EmptyState icon="inbox" title="没有待归类的内容" note="拆解出的内容找不到合适的主题时，会先放在这里。" />;
  return (
    <Sheet hint="在知识库中搜索">
      <div className="kb-wts">
        {grouped(rows).map((group) => (
          <section key={group.name} className="kb-wt-group">
            <div>
              <h2 className="kb-shelf">
                <span>{group.name}</span>
                <small>{group.rows.length}</small>
              </h2>
            </div>
            <div>
              {group.rows.map((row) => (
                <WaitingRow
                  key={row.id}
                  row={row}
                  trunk={row.trunk ? trunks.get(row.trunk) : undefined}
                  done={done.get(row.id)}
                  room={room}
                  actions={actions}
                />
              ))}
            </div>
          </section>
        ))}
        {short && <div ref={tail} />}
      </div>
    </Sheet>
  );
}
