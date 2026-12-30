// 详情最底下那本书点开的小面板：这一条拆出的每一句长到了知识树的哪儿，没长上去的为什么（前面有个＋，点了归入一个主题），另外还拆出了什么。
// 一个主题一枝：茎从它那片叶子的柄上下来，一句一片叶子长在茎上，收在最后一片的柄上；底下还收着几句的，茎往下淡掉。
// 只管画：点了去哪、移出怎么做由用的地方给。↑↓ 一行一行走（窗口里按 Tab 不停在按钮上）。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import type { Grown } from '../../bridge';
import { directionIcon, Icon } from '../../icons';
import { Button } from '../../parts';
import { LeafMark } from '../../strands';
import { ClaimMarkIcon } from '../../topic-page';
import { firstFew, planGrown, type GrownTopic } from './grownPlan';
import { stemOf } from './stem';
import './grownPanel.css';

export interface GrownPanelProps {
  grown: Grown;
  /** 去一个主题；from 是点中哪一句 */
  onTopic(id: string, from?: string): void;
  onWaiting(): void;
  /** 没归进去的一句，归入一个主题；树上一个主题都没有的时候不给 */
  onPlace?(id: string): void;
  onEntry(id: string): void;
  /** 看它的原文哪句能信；topic 是它写进去最多的那个主题 */
  onOriginal(topic: string): void;
  /** 开「存到知识库」的小窗 */
  onSave(): void;
  /** 把拆成的说法移出知识库 */
  onRemove(): void;
}

/** 叶子一片接一片长出来，从第几片起不再往后等 */
const LAST = 12;

/** 茎上的一节：高低照它量 */
const Node = () => <i data-node="" aria-hidden />;

/** 一节一节在这一枝里的高低。照排好的位置量，不照画出来的：面板刚打开时正在放大 */
const nodesOf = (branch: HTMLElement) =>
  [...branch.querySelectorAll<HTMLElement>('[data-node]')].map((node) => {
    let y = 0;
    for (let at: HTMLElement | null = node; at && at !== branch; at = at.offsetParent as HTMLElement | null) y += at.offsetTop;
    return y;
  });

interface BranchProps {
  topic: GrownTopic;
  /** 收着的都打开了 */
  open: boolean;
  onOpen(): void;
  onTopic: GrownPanelProps['onTopic'];
}

function Branch({ topic: { id, name, says, first }, open, onOpen, onTopic }: BranchProps) {
  const box = useRef<HTMLDivElement>(null);
  const [stem, setStem] = useState('');
  const folds = first === 0;
  const shown = open ? says : says.slice(0, first);
  const more = !folds && shown.length < says.length;
  useLayoutEffect(() => {
    const branch = box.current!;
    const draw = () => setStem(stemOf(branch.querySelector<HTMLElement>('[data-node]')!.offsetLeft, nodesOf(branch)));
    draw();
    // 字体晚到，折行变了：再量一遍
    const watch = new ResizeObserver(draw);
    watch.observe(branch);
    return () => watch.disconnect();
  }, [shown.length]);
  return (
    <div className="grown-branch" ref={box}>
      <svg className="grown-stem" data-more={more || undefined} aria-hidden>
        <path d={stem} pathLength={1} />
      </svg>
      <div className="grown-topic">
        <button type="button" className="grown-name part-focus" data-row="" onClick={() => onTopic(id)}>
          <LeafMark className="grown-leaf" />
          <Node />
          <span>{name}</span>
        </button>
        {folds ? (
          <button type="button" className="grown-count part-focus" aria-expanded={open} aria-label={`${name}：${says.length} 句`} onClick={onOpen}>
            {says.length} 句
            <Icon name="chevronD" size="sm" />
          </button>
        ) : (
          <span className="grown-count">{says.length} 句</span>
        )}
      </div>
      {shown.length > 0 && (
        <ul>
          {shown.map((say, n) => (
            <li key={say.id}>
              <button
                type="button"
                className="grown-say part-focus"
                data-row=""
                style={{ '--n': Math.min(open ? Math.max(0, n - first) : n, LAST) } as CSSProperties}
                onClick={() => onTopic(id, say.id)}
              >
                <span className="grown-at">
                  <Node />
                  {say.mark && <ClaimMarkIcon mark={say.mark} title />}
                </span>
                {say.text}
              </button>
            </li>
          ))}
        </ul>
      )}
      {more && (
        <More count={says.length - shown.length} word="句" onOpen={onOpen}>
          <Node />
        </More>
      )}
    </div>
  );
}

const More = ({ count, word, onOpen, children }: { count: number; word: string; onOpen(): void; children?: ReactNode }) => (
  <button type="button" className="grown-more part-focus" data-row="" onClick={onOpen}>
    {children}
    还有 {count} {word}
    <Icon name="chevronD" size="sm" />
  </button>
);

/** 一段：灰小标题，下面几行；多的先收着 */
function Rows<T>({ title, word, all, open, onOpen, children }: {
  title: string;
  word: string;
  all: readonly T[];
  open: boolean;
  onOpen(): void;
  children(one: T): ReactNode;
}) {
  if (!all.length) return null;
  const shown = open ? all : all.slice(0, firstFew(all.length));
  return (
    <section>
      <h3>{title}</h3>
      <ul>{shown.map(children)}</ul>
      {shown.length < all.length && <More count={all.length - shown.length} word={word} onOpen={onOpen} />}
    </section>
  );
}

export function GrownPanel({ grown, onTopic, onWaiting, onPlace, onEntry, onOriginal, onSave, onRemove }: GrownPanelProps) {
  const plan = useMemo(() => planGrown(grown), [grown]);
  const [opened, setOpened] = useState<ReadonlySet<string>>(new Set());
  const turn = (id: string) => () =>
    setOpened((was) => {
      const next = new Set(was);
      if (!next.delete(id)) next.add(id);
      return next;
    });
  const box = useRef<HTMLDivElement>(null);
  // 一打开焦点在面板自己身上，按键不经过这里面：在整个文档上接
  useEffect(() => {
    const step = (event: KeyboardEvent) => {
      const way = { ArrowDown: 1, ArrowUp: -1 }[event.key];
      const rows = [...box.current!.querySelectorAll<HTMLElement>('[data-row]')];
      if (!way || !rows.length) return;
      event.preventDefault();
      const here = rows.indexOf(document.activeElement as HTMLElement);
      rows[here < 0 ? 0 : Math.min(rows.length - 1, Math.max(0, here + way))]!.focus();
    };
    document.addEventListener('keydown', step);
    return () => document.removeEventListener('keydown', step);
  }, []);
  const { topics, onTree, left, others } = plan;
  return (
    <div className="grown" ref={box}>
      <div className="grown-list part-fade-y">
        {onTree > 0 && (
          <section>
            <h3>已归入知识树 {onTree} 句</h3>
            {topics.map((topic) => (
              <Branch key={topic.id} topic={topic} open={opened.has(topic.id)} onOpen={turn(topic.id)} onTopic={onTopic} />
            ))}
          </section>
        )}
        <Rows title={`未归入知识树 ${left.length} 句`} word="句" all={left} open={opened.has('left')} onOpen={turn('left')}>
          {(one) => (
            <li key={one.id} className="grown-left">
              {one.waiting ? (
                <button type="button" className="part-focus" data-row="" onClick={onWaiting}>
                  {one.text}
                  <small>{one.note}</small>
                </button>
              ) : onPlace ? (
                <button type="button" className="part-focus" data-row="" data-tip="归入一个主题" onClick={() => onPlace(one.id)}>
                  <Icon name="plus" size="sm" />
                  {one.text}
                  <small>{one.note}</small>
                </button>
              ) : (
                <p>
                  {one.text}
                  <small>{one.note}</small>
                </p>
              )}
            </li>
          )}
        </Rows>
        <Rows title={`其他内容 ${others.length} 条`} word="条" all={others} open={opened.has('others')} onOpen={turn('others')}>
          {(one) => (
            <li key={one.id}>
              <button type="button" className="grown-other part-focus" data-row="" onClick={() => onEntry(one.id)}>
                <Icon name={directionIcon(one.direction.icon)} size="md" />
                <span>{one.title}</span>
                <small>{one.direction.name}</small>
              </button>
            </li>
          )}
        </Rows>
      </div>
      <footer>
        {topics[0] && (
          <Button variant="plain" onClick={() => onOriginal(topics[0]!.id)}>
            在原文中查看
          </Button>
        )}
        <Button variant="plain" onClick={onSave}>
          存到知识库
        </Button>
        {onTree + left.length > 0 && (
          <Button variant="plain" className="grown-remove" onClick={onRemove}>
            {others.length ? '移出说法' : '移出知识库'}
          </Button>
        )}
      </footer>
    </div>
  );
}
