// 作者目录（新原型 作者目录.js）：上千位作者也好找。最上面筛选框（名字、@账号、拼音首字母，吸在顶上），
// 下面「最常收藏」一排卡片（筛选时收起），再按名字分字母（字母标题吸在筛选框下面）、或按最近收藏、收藏最多排（工具栏右边切换，directorySort）。
// 每一行：头像、名字、@账号，右边几条、最近什么时候收藏；悬停时几条左边出「置顶到侧栏」，置顶了的一直亮着。点一行去他的作者页。
// 按名字排时右边一条字母条（LetterIndex，画在列表那一栏上，不跟着滚）。几千个作者也只排版看得见的那几节（content-visibility）。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import { createPortal } from 'react-dom';
import type { Author } from '../../bridge';
import { Avatar, EmptyState, RowButton, SearchField } from '../../parts';
import { agoText } from '../../shared';
import { arrange, letterOrder, topAuthors, type Section } from './arrange';
import { useDirectorySort } from './directorySort';
import { LetterIndex } from './LetterIndex';
import type { Authors } from './useAuthors';
import './authors.css';

/** 打字以后等多久再筛（几千人时每打一个字都重排一遍会卡） */
const SETTLE_MS = 120;

export interface AuthorDirectoryProps {
  authors: Authors;
  /** 一个作者叫什么（「作者」）：空着时「没有名为「…」的作者」 */
  word: string;
  onOpen(author: Author): void;
}

export function AuthorDirectory({ authors, word, onOpen }: AuthorDirectoryProps) {
  const sort = useDirectorySort();
  const [text, setText] = useState('');
  const [query, setQuery] = useState('');
  useEffect(() => {
    const timer = setTimeout(() => setQuery(text.trim()), SETTLE_MS);
    return () => clearTimeout(timer);
  }, [text]);
  const all = authors.list;
  const q = query.toLowerCase();
  const sections = useMemo(() => arrange(all ?? [], q, sort), [all, q, sort]);
  const top = useMemo(() => topAuthors(all ?? []), [all]);
  const present = useMemo(() => new Set(sections.map((one) => one.letter ?? '')), [sections]);
  const root = useRef<HTMLDivElement>(null);
  const filter = useRef<HTMLDivElement>(null);
  // 字母条画在列表那一栏上（不在滚动区里，不跟着滚）
  const [pane, setPane] = useState<HTMLElement | null>(null);
  useLayoutEffect(() => setPane(root.current?.closest<HTMLElement>('.pane') ?? null), []);
  const now = new Date();

  /** 跳到这个字母那一组（没有就跳到它后面最近的一组）：字母标题停在筛选框下面 */
  const jump = (letter: string) => {
    const el = root.current;
    const sc = el?.closest<HTMLElement>('.scroller');
    const target = [...(el?.querySelectorAll<HTMLElement>('[data-section]') ?? [])].find((one) => letterOrder(one.dataset.section ?? '', letter) >= 0);
    if (!sc || !target) return;
    const line = sc.getBoundingClientRect().top + (parseFloat(getComputedStyle(sc).paddingTop) || 0) + (filter.current?.offsetHeight ?? 0);
    sc.scrollTop += target.getBoundingClientRect().top - line;
  };

  if (all === null) return null;
  return (
    <div ref={root} className="dir">
      <div ref={filter} className="dir-filter">
        <SearchField value={text} onChange={setText} label={`筛选${word}`} placeholder="筛选：名字、@账号或拼音首字母，例如 gjxam" />
      </div>
      {!q && top.length > 0 && (
        <section className="dir-hero" aria-label="最常收藏">
          <div className="dir-h">最常收藏</div>
          <div className="dir-hero-row">
            {top.map((author) => (
              <button key={author.id} type="button" className="dir-hero-card part-focus" data-author-id={author.id} onClick={() => onOpen(author)}>
                <Avatar src={author.avatar} name={author.name} seed={author.handle} size="lg" />
                <b data-content="">{author.name}</b>
                <span>{author.count} 条</span>
              </button>
            ))}
          </div>
        </section>
      )}
      {sections.length === 0 ? (
        q ? <EmptyState icon="search" title={`没有名为「${query}」的${word}`} note="请尝试拼音首字母，或仅输入名字中的一个字。" /> : null
      ) : (
        sections.map((section, index) => <Group key={section.letter ?? index} section={section} q={q} now={now} onOpen={onOpen} onPin={authors.pin} />)
      )}
      {pane && sort === 'name' && sections.length > 0 && createPortal(<LetterIndex present={present} onJump={jump} />, pane)}
    </div>
  );
}

function Group({ section, q, now, onOpen, onPin }: { section: Section; q: string; now: Date; onOpen(author: Author): void; onPin: Authors['pin'] }) {
  // 没排版的那几节先按这么高占位（滚到了才真的排）
  const style = { '--dir-rows': section.authors.length } as CSSProperties;
  return (
    <section className="dir-sec" data-section={section.letter ?? undefined} data-lettered={section.letter === null ? undefined : ''} style={style}>
      {section.letter !== null && (
        <h2 className="dir-letter">
          {section.letter}
          <span>{section.authors.length}</span>
        </h2>
      )}
      <ul className="dir-list">
        {section.authors.map((author) => (
          <li key={author.id} className="dir-row" data-author-id={author.id}>
            <button type="button" className="dir-open part-focus" onClick={() => onOpen(author)}>
              <Avatar src={author.avatar} name={author.name} seed={author.handle} size="md" />
              <span className="dir-who" data-content="">
                <span className="dir-name">
                  <Marked text={author.name} q={q} />
                </span>
                <span className="dir-handle">@{author.handle}</span>
              </span>
              <span className="dir-meta">
                <b>{author.count} 条</b>
                <span>{agoText(author.lastSaved, now)}</span>
              </span>
            </button>
            <RowButton
              className="dir-pin"
              icon="pin"
              label={author.pinned ? '取消置顶' : '置顶到侧栏'}
              pressed={author.pinned}
              onClick={() => onPin(author, !author.pinned)}
            />
          </li>
        ))}
      </ul>
    </section>
  );
}

/** 名字里筛中的那几个字划出来（q 已经小写） */
function Marked({ text, q }: { text: string; q: string }) {
  const at = q ? text.toLowerCase().indexOf(q) : -1;
  if (at < 0) return text;
  return (
    <>
      {text.slice(0, at)}
      <mark>{text.slice(at, at + q.length)}</mark>
      {text.slice(at + q.length)}
    </>
  );
}
