// 在知识库里找到的：右边按主题一组一组列对上的说法，最后是条目；左边的知识树只亮找到的那几片叶子，各引一根线过来。
import { useLayoutEffect, useMemo, useRef, useState, type KeyboardEvent, type ReactNode } from 'react';
import { openBar } from '../../assistant';
import type { FoundClaim, FoundEntry, KnowledgeFound, KnowledgeTree } from '../../bridge';
import { directionIcon, Icon } from '../../icons';
import type { Asked } from '../../knowledge';
import { KnowledgeTreeView, useAskPlace, type RecentFocus, type Target } from '../../knowledge-tree';
import { KB } from '../../nav';
import { Button, EmptyState, isComposing } from '../../parts';
import { BLANK } from '../../search';
import { ClaimMarkIcon, openTopic } from '../../topic-page';
import { arrived, justAsked } from './asked';
import { chainOf, groupsOf, MOST, struckNote, type Group } from './groups';
import { Threads } from './Threads';
import './find.css';

export interface FindPageProps {
  /** 找的是哪一句 */
  q: string;
  found: Asked<KnowledgeFound>;
  /** 左边的树：还没到是 undefined，没有（没要到、知识库还空着）是 null，右边一栏占满 */
  tree: KnowledgeTree | null | undefined;
  now: string;
  /** 没要到时右边写什么 */
  failed: ReactNode;
  onOpen(target: Target): void;
  onOpenEntry(entry: FoundEntry): void;
  /** 带着这句话去全部内容里搜 */
  onSearchAll(): void;
  topicPeek(id: string): ReactNode;
}

/** 每一句看到哪儿、从哪一行走开的：退回来还在原处 */
const left = new Map<string, { top: number; row?: string | undefined }>();
/** 上一回树上写着哪几个名字：新的一回到之前，树照它留着地方，不来回挪 */
let named: RecentFocus['lit'] = [];

/** 标记贴着最后两个字，不自己掉到下一行；句末是全角标点时，标记坐进它空着的那半格 */
function Say({ claim: { text, mark } }: { claim: Pick<FoundClaim, 'text' | 'mark'> }) {
  const chars = [...text];
  return (
    <>
      {chars.slice(0, -2).join('')}
      <span className="kb-fd-end" data-snug={/[。！？；，、：」』）】》]$/.test(text) || undefined}>
        {chars.slice(-2).join('')}
        <ClaimMarkIcon mark={mark} title />
      </span>
    </>
  );
}

/** 不算数了的一句：划掉，下面写着现在是哪一句 */
const Struck = ({ claim: { text, struck }, note }: { claim: FoundClaim; note: string | null }) => (
  <span className="kb-fd-old" data-wrong={struck?.state === 'wrong' || undefined}>
    <s>{text}</s>
    {note && <small>{note}</small>}
  </span>
);

interface RowProps {
  /** 这一行是什么：退回来照它找 */
  id: string;
  className: string;
  onOpen(): void;
  children: ReactNode;
}

const Row = ({ id, className, onOpen, children }: RowProps) => (
  <button type="button" className={`${className} part-focus`} data-row={id} onClick={onOpen}>
    {children}
  </button>
);

/** 停在哪一组上：鼠标指着的，或键盘停在它的某一行上 */
interface Hold {
  point(id?: string): void;
  focus(id?: string): void;
}

interface TopicGroupProps {
  group: Group;
  /** 停着的就是这一组：它那根线和那片叶子照旧，别的退淡 */
  on: boolean;
  hold: Hold;
  open(row: string, topic: string): void;
}

function TopicGroup({ group, on, hold, open }: TopicGroupProps) {
  const to = (row: string) => () => open(row, group.id);
  return (
    <section
      className="kb-fd-topic"
      data-on={on || undefined}
      onPointerEnter={() => hold.point(group.id)}
      onPointerLeave={() => hold.point()}
      // 点过一下、退回来时焦点还在那一行上的不算：看得见焦点框的才算停着
      onFocus={(event) => event.target.matches(':focus-visible') && hold.focus(group.id)}
      onBlur={() => hold.focus()}
    >
      <h2>
        <span className="kb-fd-knot" data-knot={group.id} aria-hidden />
        <Row id={group.id} className="kb-fd-name" onOpen={to(group.id)}>
          {group.name}
        </Row>
      </h2>
      {group.path.length > 0 && <p>{group.path.map((one) => one.name).join(' › ')}</p>}
      <ul>
        {group.says.map((claim) => (
          <li key={claim.id}>
            <Row id={claim.id} className="kb-fd-say" onOpen={to(claim.id)}>
              {claim.struck ? <Struck claim={claim} note={struckNote(claim, group.says)} /> : <Say claim={claim} />}
            </Row>
          </li>
        ))}
        {!group.says.length && group.line && (
          <li>
            <Row id={`${group.id}/line`} className="kb-fd-say" onOpen={to(`${group.id}/line`)}>
              {group.line}
            </Row>
          </li>
        )}
      </ul>
    </section>
  );
}

function Entries({ entries, open }: { entries: readonly FoundEntry[]; open(entry: FoundEntry): void }) {
  return (
    <section className="kb-fd-entries">
      <h2>条目</h2>
      <ul>
        {entries.slice(0, MOST.entries).map((entry) => (
          <li key={entry.id}>
            <Row id={entry.id} className="kb-fd-entry" onOpen={() => open(entry)}>
              <Icon name={directionIcon(entry.direction.icon)} size="md" />
              <span>
                <b>{entry.title}</b>
                {entry.summary && <small>{entry.summary}</small>}
              </span>
            </Row>
          </li>
        ))}
      </ul>
    </section>
  );
}

export function FindPage({ q, found, tree, now, failed, onOpen, onOpenEntry, onSearchAll, topicPeek }: FindPageProps) {
  const value = found.phase === 'ready' ? found.value : null;
  const groups = useMemo(() => (value ? groupsOf(value, tree?.trunks ?? []) : []), [value, tree]);
  const some = groups.length + (value?.entries.length ?? 0) > 0;
  const none = value !== null && !value.thinking && !some;
  // 同样几个主题不重新亮一遍
  const play = `${q}\n${groups.map((group) => group.id).join('\n')}`;
  const [pointed, setPointed] = useState<string>();
  const [focused, setFocused] = useState<string>();
  const on = pointed ?? focused;
  // 键盘挪了地方，听键盘的；鼠标再指到哪一组上，听鼠标的
  const hold = useMemo(
    (): Hold => ({
      point: setPointed,
      focus: (id) => {
        setFocused(id);
        if (id) setPointed(undefined);
      },
    }),
    [],
  );
  const focus = useMemo((): RecentFocus => {
    const lit = groups.map(chainOf);
    if (lit.length) named = lit;
    return { id: play, lit, all: [named], tips: groups.map((group) => group.id) };
  }, [play, tree]);
  const beside = useAskPlace();

  const side = useRef<HTMLElement>(null);
  /** 刚搜过来的从头看；退回来的回到原处，停在走开的那一行上 */
  const [fresh] = useState(() => justAsked(q));
  useLayoutEffect(() => {
    if (fresh) {
      left.delete(q);
      arrived();
      // 按 ↓ 从头一行起
      side.current!.focus({ preventScroll: true });
    }
    return () => void left.set(q, { ...left.get(q), top: side.current?.scrollTop ?? 0 });
  }, [q, fresh]);
  const back = useRef(false);
  useLayoutEffect(() => {
    if (!(some || none) || back.current) return;
    back.current = true;
    const at = left.get(q);
    if (!at) return;
    left.set(q, { top: at.top });
    side.current!.scrollTop = at.top;
    if (at.row) side.current!.querySelector<HTMLElement>(`[data-row="${CSS.escape(at.row)}"]`)?.focus({ preventScroll: true });
  }, [some, none, q]);
  const go = (row: string, open: () => void) => {
    left.set(q, { top: 0, row });
    open();
  };

  /** ↑↓ 在一行一行之间走（窗口里按 Tab 不停在按钮上），头一行再往上回到底下的框，带着这句话 */
  const step = (event: KeyboardEvent<HTMLElement>) => {
    const way = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (!way || isComposing(event.nativeEvent)) return;
    const rows = [...side.current!.querySelectorAll<HTMLElement>('[data-row]')];
    const here = rows.indexOf(event.target as HTMLElement);
    if (!rows.length || (here < 0 && (event.target !== side.current || way < 0))) return;
    event.preventDefault();
    if (here + way < 0) openBar({ ...BLANK, source: KB, q });
    else rows[Math.min(here + way, rows.length - 1)]!.focus();
  };

  return (
    <div className="kb-fd" data-alone={tree === null || undefined} onKeyDown={step}>
      <div className="kb-fd-tree" ref={beside}>
        {tree && <KnowledgeTreeView tree={tree} now={now} onOpen={onOpen} topicPeek={topicPeek} recent={focus} only={on} />}
      </div>
      <section className="kb-fd-side" ref={side} tabIndex={-1} aria-label="找到的内容" aria-busy={found.phase === 'loading' || value?.thinking}>
        {found.phase === 'loading' && (
          <p className="kb-fd-note" role="status" data-late="">
            正在查找
          </p>
        )}
        {value?.thinking && (
          <p className="kb-fd-note" role="status">
            正在按含义查找
          </p>
        )}
        {value?.near && !value.thinking && some && (
          <p className="kb-fd-note" role="status">
            没有完全符合的结果，以下内容比较接近
          </p>
        )}
        {groups.map((group) => (
          <TopicGroup key={group.id} group={group} on={group.id === on} hold={hold} open={(row, id) => go(row, () => openTopic(id, row))} />
        ))}
        {value && value.entries.length > 0 && <Entries entries={value.entries} open={(entry) => go(entry.id, () => onOpenEntry(entry))} />}
        {value?.wordsOnly && !value.thinking && some && <p className="kb-fd-foot">本次仅按文字匹配</p>}
        {none && (
          <EmptyState icon="search" title="没有找到相关内容" note={value.wordsOnly ? '本次仅按文字匹配' : undefined}>
            <Button size="sm" data-row="all" onClick={() => go('all', onSearchAll)}>
              在全部内容中搜索
            </Button>
          </EmptyState>
        )}
        {failed}
      </section>
      <Threads play={play} />
    </div>
  );
}
