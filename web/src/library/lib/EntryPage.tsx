// 一个条目的页。左边是它从哪条收藏来、同一条收藏还拆出了什么、进了哪个主题，从来源那个点上牵着线；中间是它自己，照它拿来做什么摆；
// 右边是知识点进了的主题、提示词的配图、写作方法的几个数。↑↓ 换上一条、下一条。
import { useEffect, useLayoutEffect, useRef, type CSSProperties } from 'react';
import type { Direction, Entry, SourceItem, WindowShell } from '../../bridge';
import { directionIcon, Icon } from '../../icons';
import { neighbours, OFF_TREE, useDirections, useEntry } from '../../knowledge';
import { kbPage, navGo } from '../../nav';
import { Button, LetterBadge, Picture } from '../../parts';
import { countText } from '../../shared';
import { LeafMark } from '../../strands';
import { readOriginal, openTopic } from '../../topic-page';
import { ageOf } from './age';
import { drawWeaves } from './drawWeave';
import { useEditing } from './editing';
import { EntryBody } from './EntryBody';
import { EntryEdit } from './EntryEdit';
import { Failed } from './Failed';
import { IdeaLink, IdeaMark } from './Idea';
import { Phrased } from './Phrased';
import { canResplit, turnTo, type Resplit } from './EntryTools';
import { Sheet } from './Sheet';
import { firstQuote, reachable, Source } from './Source';
import { onStep } from './step';
import { field } from './text';
import { drawVine } from './vine';
import './entryPage.css';

/** 每一条停在哪：去看原文、主题，回来还在原处 */
const scrolled = new Map<string, number>();

interface Props {
  shell: WindowShell;
  id: string;
  /** 去那条收藏所在的来源页打开它；quote：到了标哪一句 */
  onOpenItem(item: SourceItem, quote?: string): void;
  onResplit: Resplit;
}

export function EntryPage({ shell, id, onOpenItem, onResplit }: Props) {
  const { entry, again } = useEntry(shell, id);
  const { directions } = useDirections(shell);
  if (entry.phase === 'loading' || !directions || directions.phase === 'loading') return null;
  if (entry.phase === 'failed') return <Failed title="无法打开这个条目" offline={entry.offline} message={entry.message} again={again} />;
  const value = entry.value;
  const direction = directions.phase === 'ready' ? directions.value.directions.find((one) => one.id === value.direction.id) : undefined;
  return <View key={id} shell={shell} entry={value} direction={direction} onOpenItem={onOpenItem} onResplit={onResplit} />;
}

/** ↑↓、J K 换上一条、下一条 */
function useTurns(shell: WindowShell, entry: Entry): void {
  useEffect(
    () =>
      onStep((way) => {
        const to = neighbours(shell, entry.direction.id, entry.id)[way];
        if (to) turnTo(to);
      }),
    [shell, entry.direction.id, entry.id],
  );
}

function View({ shell, entry, direction, onOpenItem, onResplit }: Omit<Props, 'id'> & { entry: Entry; direction: Direction | undefined }) {
  const box = useRef<HTMLDivElement>(null);
  const editing = useEditing();
  const use = direction?.use ?? 'read';
  const topics = use === 'look' ? [...new Map(entry.claims.flatMap((one) => (one.topic ? [[one.topic.id, one.topic] as const] : []))).values()] : entry.topics;
  useTurns(shell, entry);
  const draw = () => {
    const el = box.current!;
    el.style.minHeight = '';
    if (use === 'look') {
      drawWeaves([{ box: el, topicOfSay: entry.claims.map((one) => (one.topic ? topics.findIndex((topic) => topic.id === one.topic!.id) : undefined)) }]);
    } else drawVine(el);
    // 左右两栏是摆上去的：比中间长的时候也滚得到
    const low = [...el.querySelectorAll<HTMLElement>(':scope > aside')].map((one) => one.offsetTop + one.offsetHeight);
    if (Math.max(...low) > el.offsetHeight) el.style.minHeight = `${Math.max(...low)}px`;
  };
  useLayoutEffect(draw);
  // 字体、图片到了，摆的位置会变：内容一变大小就重画
  useLayoutEffect(() => {
    const watch = new ResizeObserver(draw);
    watch.observe(box.current!.querySelector('.kb-en-art')!);
    return () => watch.disconnect();
  }, [entry.id, use]);
  useLayoutEffect(() => {
    const scroller = box.current!.closest('.kb-lib-scroll')!;
    scroller.scrollTop = scrolled.get(entry.id) ?? 0;
    const note = () => scrolled.set(entry.id, scroller.scrollTop);
    scroller.addEventListener('scroll', note, { passive: true });
    return () => scroller.removeEventListener('scroll', note);
  }, [entry.id]);

  const item = entry.item;
  const to = reachable(item) ? (quote?: string) => onOpenItem(item, quote) : null;
  const group = direction?.group ? field(entry.fields, direction.group) : undefined;
  const said = use === 'read' ? entry.take?.text : undefined;
  const changing = editing?.id === entry.id ? editing.field : undefined;
  const edit = (field: 'title' | 'summary', big = false) => (
    <EntryEdit key={field} shell={shell} id={entry.id} field={field} value={entry[field]} big={big} />
  );
  return (
    <div className="kb-en" data-use={use}>
      <div className="kb-en-in" data-age={ageOf(item.savedAt)} ref={box}>
        <svg className="kb-lines" aria-hidden="true" />
        <aside className="kb-en-src">
          <h4>来自</h4>
          {to ? (
            <button type="button" className="kb-en-from part-focus" title={item.title} onClick={() => to(firstQuote(entry))}>
              <Source item={item} />
            </button>
          ) : (
            <div className="kb-en-from" title={item.title}>
              <Source item={item} />
            </div>
          )}
          <p className="kb-en-orig">{item.title}</p>
          {entry.siblings.length > 0 && (
            <>
              <h4>同一条收藏的其他条目</h4>
              <ul>
                {entry.siblings.map((one) => (
                  <li key={one.id}>
                    <button
                      type="button"
                      className="part-focus"
                      data-limb=""
                      onClick={() => (one.direction.onTree ? readOriginal(item.key) : navGo(kbPage(['entry', one.id])))}
                    >
                      <Icon name={directionIcon(one.direction.icon)} size="sm" />
                      <span>{one.title}</span>
                    </button>
                  </li>
                ))}
              </ul>
            </>
          )}
          {use !== 'look' && topics.length > 0 && (
            <>
              <h4>相关主题</h4>
              <ul>
                {topics.map((one) => (
                  <li key={one.id}>
                    <button type="button" className="part-focus" data-limb="" onClick={() => openTopic(one.id, entry.id)}>
                      <LeafMark className="kb-en-leaf" style={{ '--kb-leaf': `var(--c-kb-leaf-${ageOf(item.savedAt) + 1})` } as CSSProperties} />
                      <span>{one.name}</span>
                    </button>
                  </li>
                ))}
              </ul>
            </>
          )}
        </aside>
        <article className="kb-en-art">
          <header className="kb-en-head" data-face={use === 'open' ? '' : undefined}>
            {use === 'open' && <LetterBadge name={entry.title} />}
            <div>
              <p className="kb-en-kind">
                <Icon name={directionIcon(entry.direction.icon)} size="sm" />
                {[entry.direction.onTree ? OFF_TREE : entry.direction.name, group].filter(Boolean).join(' · ')}
                {entry.idea && <IdeaMark shell={shell} id={entry.id} idea={entry.idea} />}
                {entry.idea?.url && <IdeaLink shell={shell} url={entry.idea.url} />}
              </p>
              {said ? (
                <h1 className="kb-en-said">
                  <Phrased text={said} />
                </h1>
              ) : changing === 'title' ? (
                edit('title', true)
              ) : (
                <h1>
                  <Phrased text={entry.title} />
                </h1>
              )}
            </div>
          </header>
          {said && (changing === 'title' ? <div className="kb-en-gist">{edit('title')}</div> : <p className="kb-en-gist">{entry.title}</p>)}
          {changing === 'summary' ? (
            <div className={said ? 'kb-en-lead' : 'kb-en-gist'}>{edit('summary')}</div>
          ) : (
            entry.summary && <p className={said ? 'kb-en-lead' : 'kb-en-gist'}>{entry.summary}</p>
          )}
          {!entry.made.current && (
            <p className="kb-en-note">
              拆解方向已修改，此条目按修改前的说明拆解
              {canResplit(entry, direction) && (
                <Button variant="plain" onClick={() => onResplit(entry.item, entry.direction.id)}>
                  重新拆解
                </Button>
              )}
            </p>
          )}
          {entry.stake && <p className="kb-en-note" data-stake="">{entry.stake}</p>}
          <EntryBody shell={shell} entry={entry} use={use} group={group} groupName={direction?.group ?? undefined} to={to} />
          {entry.near.length > 0 && (
            <>
              <h2>相近条目</h2>
              <ul className="kb-en-near">
                {entry.near.map((one) => (
                  <li key={one.id}>
                    <button type="button" className="part-focus" onClick={() => navGo(kbPage(['entry', one.id]))}>
                      <b>{one.title}</b>
                      <span>{one.item.author || one.item.title}</span>
                    </button>
                  </li>
                ))}
              </ul>
            </>
          )}
        </article>
        <Side entry={entry} use={use} topics={topics} />
      </div>
    </div>
  );
}

function Side({ entry, use, topics }: { entry: Entry; use: string; topics: Entry['topics'] }) {
  if (use === 'look') {
    return (
      <aside className="kb-en-side kb-en-tops" data-weave-tops="">
        {topics.map((topic, t) => (
          <button type="button" key={topic.id} className="part-focus" data-t={t} onClick={() => openTopic(topic.id, entry.id)}>
            {topic.name}
          </button>
        ))}
      </aside>
    );
  }
  if (use === 'copy' && entry.cover) {
    const [width, height] = entry.coverSize ?? [];
    return (
      <aside className="kb-en-side">
        <figure>
          <Picture src={entry.cover} edge style={{ aspectRatio: width && height ? width / height : undefined }} />
        </figure>
      </aside>
    );
  }
  const { views, saves } = entry.item.stats ?? {};
  if (use !== 'read' || (typeof views !== 'number' && typeof saves !== 'number')) return <aside className="kb-en-side" />;
  return (
    <aside className="kb-en-side">
      <dl>
        {typeof views === 'number' && (
          <>
            <dt>看</dt>
            <dd>{countText(views, ' ')}</dd>
          </>
        )}
        {typeof saves === 'number' && (
          <>
            <dt>存</dt>
            <dd>{countText(saves, ' ')}</dd>
          </>
        )}
      </dl>
    </aside>
  );
}

/** 条目页和列表页一样：自己滚，底下浮着提问框 */
export function EntrySheet(props: Props) {
  return (
    <Sheet hint="在知识库中搜索">
      <EntryPage {...props} />
    </Sheet>
  );
}
