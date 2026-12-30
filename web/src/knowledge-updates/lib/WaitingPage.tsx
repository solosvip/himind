// 待归类：没有合适的主题能收、条数又不够单独开一个的，先放在这里等你定；没地方放的几页摞成一摞，可能是同一样东西的两页并排，也在这里。
// 办完的留在原处，能撤销；一摞里只拿走其中一页的，那一页当场走了，提示条上能撤销。
import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { KnowledgeChange, LoosePage, SourceItem, Waiting, WaitingCell, WaitingStack, WindowShell } from '../../bridge';
import { changeKnowledge, useTree, type Choice } from '../../knowledge';
import type { Target } from '../../knowledge-tree';
import { Sheet } from '../../library';
import { EmptyState, showToast } from '../../parts';
import { StackRow, TwinRow, type LooseActions } from './LooseRows';
import { pickBranch, pickHome, pickTopic } from './PlacePanel';
import { branchNear, nearest } from './places';
import { useLooseDrag } from './useLooseDrag';
import { grouped, keep, paired, pagesIn, TRUNKS, type Done } from './waiting';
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
  /** 拖着一页时，收着的侧栏浮出来 */
  onPeek(on: boolean): void;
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

/** 办过的留在原处的那一列 */
function useKept<T extends { readonly id: string }>(rows: readonly T[], done: ReadonlyMap<string, Done>): readonly T[] {
  const seen = useRef<readonly T[]>([]);
  return useMemo(() => (seen.current = keep(seen.current, rows, done)), [rows, done]);
}

function Group({ name, count, children }: { name: string; count: number; children: ReactNode }) {
  return (
    <section className="kb-wt-group">
      <div>
        <h2 className="kb-shelf">
          <span>{name}</span>
          <small>{count}</small>
        </h2>
      </div>
      <div>{children}</div>
    </section>
  );
}

export function WaitingPage({ shell, waiting, onMore, onOpenItem, onOpen, onPeek }: WaitingPageProps) {
  const [done, setDone] = useState<ReadonlyMap<string, Done>>(new Map());
  const byKey = useByKey();
  const rows = useKept(waiting.rows, done), stacks = useKept(waiting.stacks, done);
  const twins = useKept(useMemo(() => paired(waiting.twins), [waiting.twins]), done);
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
  const act = async (ids: readonly string[], change: KnowledgeChange, text: string, gone = false, label?: string) => {
    const entry = { text, gone, byKey: byKey.current };
    mark(ids, { ...entry, turn: '' });
    const result = await changeKnowledge(shell, change, { label, onBack: () => mark(ids, null) });
    if (result.ok) return mark(ids, { ...entry, turn: result.value.turn });
    mark(ids, null);
    failed(result, '保存');
  };
  const failed = (why: { reason: string; message: string }, what: string) =>
    showToast(why.reason === 'offline' ? `无法连接后台，未能${what}` : `${what}失败：${why.message}`, { icon: 'alert' });
  const undo = async (entry: Done) => {
    const result = await changeKnowledge(shell, { op: 'undo', turn: entry.turn });
    if (result.ok) return mark([...done].filter(([, one]) => one.turn === entry.turn).map(([id]) => id), null);
    failed(result, '撤销');
  };
  const actions: RowActions = {
    create: (row, at) =>
      pickBranch(shell, at, branchNear(nearest(row.near)), (to) =>
        void act([row.id], { op: 'place', id: row.id, to: to.id }, `已在「${to.name}」下新建主题`)),
    move: (row, at) => pickTopic(shell, at, (to) => void act([row.id], { op: 'place', id: row.id, to: to.id }, `已移到「${to.name}」`)),
    join: (row, topic) => void act([row.id], { op: 'place', id: row.id, to: topic.id }, `已归入「${topic.name}」`),
    drop: (row) => void act([row.id], { op: 'remove', id: row.id }, '已移出待归类，条目仍保留在知识库', true),
    trunk: ({ id, name }) => {
      const mine = rows.filter((row) => row.trunk === id).map((row) => row.id);
      void act(mine, { op: 'accept', id, name }, `已新增主干「${name}」，稍后重新归类`);
    },
    undo,
    openItem: onOpenItem,
    open: onOpen,
  };

  /** 整摞放到一处下面 */
  const put = (stack: WaitingStack, to: Pick<Choice, 'id' | 'name'>) => {
    const many = pagesIn(stack), text = many > 1 ? `${many} 页都放到「${to.name}」下面了` : `已放到「${to.name}」下面`;
    void act([stack.id], { op: 'move', ids: stack.pages.map((page) => page.id), to: to.id }, text, false, `把${many > 1 ? ` ${many} 页` : '一页'}放到「${to.name}」下面`);
  };
  /** 只拿走其中一页：它从这一摞里走了，提示条上能撤销 */
  const putOne = async (page: LoosePage, to: Pick<Choice, 'id' | 'name'>) => {
    const label = `把「${page.name}」放到「${to.name}」下面`;
    const result = await changeKnowledge(shell, { op: 'move', ids: [page.id], to: to.id }, { label });
    if (!result.ok) return failed(result, '保存');
    const back = async () => {
      const undone = await changeKnowledge(shell, { op: 'undo', turn: result.value.turn });
      if (!undone.ok) failed(undone, '撤销');
    };
    showToast(`已${label}`, { actions: [{ label: '撤销', onClick: () => void back() }] });
  };
  const nearOf = ({ near }: WaitingStack) => (near ? [...near.path, near.name] : []);
  const loose: LooseActions = {
    open: (page) => onOpen({ kind: 'topic', id: page.id }),
    trunk: (stack) => {
      const many = pagesIn(stack);
      void act([stack.id], { op: 'create', kind: 'trunk', name: stack.name! }, `已新增主干「${stack.name}」，${many} 页${many > 1 ? '都' : ''}放上去了`);
    },
    near: (stack) => put(stack, stack.near!),
    elsewhere: (stack, at) => pickHome(shell, at, nearOf(stack), (to) => put(stack, to)),
    one: (page, stack, at) => pickHome(shell, at, nearOf(stack), (to) => void putOne(page, to)),
    merge: ({ pages }) => {
      const [from, into] = [pages[0]!, pages.at(-1)!];
      void act([`${from.id}+${into.id}`], { op: 'merge', ids: [from.id], into: into.id }, `已合成一页「${into.name}」，「${from.name}」记成它的另一个名字`);
    },
    apart: ({ pages }) => void act([pages.map((page) => page.id).join('+')], { op: 'apart', ids: pages.map((page) => page.id) }, '两页分开留着，以后不再提', true),
    undo,
  };
  const { layer, gripOf } = useLooseDrag({
    stacks: room.trunks ? stacks.filter((stack) => !done.has(stack.id)) : [],
    onDrop: ({ page, stack }, to) => (stack.pages.length > 1 ? void putOne(page, to) : put(stack, to)),
    onPeek,
  });

  if (!rows.length && !stacks.length && !twins.length) {
    return <EmptyState icon="inbox" title="没有待归类的内容" note="没找到合适位置的内容会先放在这里。" />;
  }
  const row = (one: WaitingCell) => (
    <WaitingRow key={one.id} row={one} trunk={one.trunk ? trunks.get(one.trunk) : undefined} done={done.get(one.id)} room={room} actions={actions} />
  );
  const groups = grouped(rows), asking = groups.find((group) => group.name === TRUNKS)?.rows ?? [];
  return (
    <Sheet>
      <div className="kb-wts">
        {stacks.length + asking.length > 0 && (
          <Group name={TRUNKS} count={stacks.length + asking.length}>
            {stacks.map((stack) => (
              <StackRow key={stack.id} stack={stack} done={done.get(stack.id)} room={room.trunks} gripOf={gripOf} actions={loose} />
            ))}
            {asking.map(row)}
          </Group>
        )}
        {twins.length > 0 && (
          <Group name="可能是同一样" count={twins.length}>
            {twins.map((twin) => (
              <TwinRow key={twin.id} id={twin.id} twin={twin} done={done.get(twin.id)} actions={loose} />
            ))}
          </Group>
        )}
        {groups.map((group) => group.name !== TRUNKS && (
          <Group key={group.name} name={group.name} count={group.rows.length}>
            {group.rows.map(row)}
          </Group>
        ))}
        {short && <div ref={tail} />}
      </div>
      {layer}
    </Sheet>
  );
}
