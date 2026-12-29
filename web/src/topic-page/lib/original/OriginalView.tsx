// 一条收藏的原文，哪句能信：查过的话在字上画着线、长着叶子，旁边挨着它写站不站得住、差在哪、查过哪。
// 左边照旧是这个主题的来源，正看着的那条亮着。点中一处，字、叶子、理由、牵着的线和它查过的几处一起亮；指着时先淡淡亮一下。
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type MouseEvent, type PointerEvent } from 'react';
import type { Original, SourceItem, Topic } from '../../../bridge';
import { Icon } from '../../../icons';
import { navBeforeChange } from '../../../nav';
import { dateText, dayDate } from '../../../shared';
import { aimDone, noteAimed, restAt } from '../aim';
import { STANDINGS } from '../ClaimMark';
import { growVine, paintVine, type Drawn } from '../drawPage';
import { PageAsk } from '../PageAsk';
import { withDates } from '../prose';
import { sitesOf } from '../sites';
import { slideTo } from '../slide';
import { Sources } from '../Sources';
import { Spelled } from '../Spelled';
import { Sprigs } from '../Twig';
import { useColumns } from '../useColumns';
import { Words } from '../Words';
import { placeReasons, settleIn, showInTables, vineOf, type Wire } from './drawOriginal';
import { checkedOn, rankEntries } from './heading';
import { Reason } from './Reason';
import { Sheet } from './Sheet';
import { sheetOf, wordsAt } from './sheetText';
import '../topicPage.css';
import '../topicBlocks.css';
import './originalPage.css';

interface Kept {
  top: number;
  picked: number | null;
  opened: ReadonlySet<number>;
}
/** 每一页滚到哪、点着哪一处、展开了哪几截：去主题页看一眼再回来，还在原处 */
const kept = new Map<string, Kept>();
const FRESH: Kept = { top: 0, picked: null, opened: new Set() };

interface OriginalViewProps {
  original: Original;
  /** 从哪个主题看的；没长到树上的没有 */
  topic: Topic | null;
  now: string;
  /** 回主题页 */
  onBack(): void;
  onOpenTopic(topic: string, claim: string): void;
  onOpenOriginal(key: string): void;
  /** quote：到了那条收藏，标哪一句 */
  onOpenItem(item: SourceItem, quote?: string): void;
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
}

/** 点的、指的是第几处批注：几句叠着的算画着线的那一句 */
const noteAt = (target: EventTarget): number | null => {
  const at = (target as Element).closest<HTMLElement>('[data-note]')?.dataset.note?.split(' ')[0];
  return at === undefined ? null : Number(at);
};

export function OriginalView(props: OriginalViewProps) {
  const { original, topic, now, onOpenOriginal, onOpenItem, onOpenTopic, onOpenUrl } = props;
  const { item, notes } = original, place = `${item.key} ${topic?.id ?? ''}`;
  const { ref, size, columns, fit } = useColumns();
  const ready = size !== null && size.width > 0;
  const today = useMemo(() => new Date(now), [now]);
  const text = useMemo(() => sheetOf(original), [original]);
  const [head, ...rest] = useMemo(() => rankEntries(original, topic?.id), [original, topic]);
  // 没有自己一页的那一份，点了落到它头一句上：一句都没长到树上的不列
  const firstOf = (entry: { id: string }) => notes.findIndex((note) => note.entry === entry.id);
  const others = rest.filter((one) => !one.onTree || firstOf(one) >= 0);
  // 写进别的主题的那几句也查过，它们翻过的网页接在后面
  const sites = useMemo(() => sitesOf([...(topic?.claims ?? []), ...notes.map(({ claim, checked }) => ({ id: claim, checked }))]), [topic, notes]);
  const items = !topic ? [item] : topic.sources.some((one) => one.key === item.key) ? topic.sources : [item, ...topic.sources];

  const [last] = useState(() => kept.get(place) ?? FRESH);
  // 从树上哪一句的依据走来的，先点中它那一处
  const [aim] = useState(() => noteAimed(item.key, notes));
  useEffect(aimDone, []);
  const [asked, setPicked] = useState(aim ?? last.picked);
  const [opened, setOpened] = useState(last.opened);
  // 点着的那一处改没了
  const picked = asked !== null && notes[asked] ? asked : null;

  const scroller = useRef<HTMLDivElement>(null);
  const page = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const drawn = useRef<Drawn | null>(null);
  /** 线还在长：这时不停手画，让它自己长到头 */
  const growing = useRef<(() => void) | null>(null);
  const settled = useRef(false);
  const [wires, setWires] = useState<readonly Wire[] | null>(null);
  const [askAt, setAskAt] = useState<number | null>(null);

  /** 第几处批注在纸上的头一截 */
  const spotOf = (note: number) => page.current!.querySelector(`.or-line [data-note~="${note}"]`);
  // 滚到走来的那一处，不是从哪一句来的滚回上次看到的地方；换页前一刻记下
  useLayoutEffect(() => {
    if (!ready) return;
    const box = scroller.current!;
    showInTables(page.current!);
    box.scrollTop = aim === null ? (kept.get(place)?.top ?? 0) : 0;
    const rest = aim === null ? null : restAt(box, spotOf(aim));
    if (rest !== null) box.scrollTop = rest;
    return navBeforeChange(() => kept.set(place, { ...(kept.get(place) ?? FRESH), top: box.scrollTop }));
  }, [place, ready, aim]);
  useLayoutEffect(() => void kept.set(place, { ...(kept.get(place) ?? FRESH), picked, opened }), [place, picked, opened]);

  // 量一遍，摆右边的理由、画左边那束线
  useLayoutEffect(() => {
    const root = page.current;
    if (!root || !size) return;
    const vine = () => {
      drawn.current = columns === 3 ? vineOf(root, { item: item.key, notes, sites, picked }) : null;
      if (drawn.current && canvas.current && !growing.current) paintVine(canvas.current, drawn.current);
    };
    const draw = () => {
      const art = root.querySelector('.tp-art')!.getBoundingClientRect();
      setWires(placeReasons(root));
      setAskAt(art.left + art.width / 2 - root.getBoundingClientRect().left);
      vine();
    };
    draw();
    // 字体、图片晚到，段落换行变了：再量一遍；左边收着的几处展开了，只有那束线跟着走
    const watch = new ResizeObserver((seen) => (seen.some((one) => one.target === root) ? draw() : vine()));
    const side = root.querySelector('.tp-src');
    watch.observe(root);
    if (side) watch.observe(side);
    return () => watch.disconnect();
  }, [item.key, notes, text, sites, picked, opened, columns, size]);

  // 点着的那一处亮起来：字太多，不重画，直接记在元素上
  useLayoutEffect(() => {
    for (const one of page.current?.querySelectorAll<HTMLElement>('[data-note]') ?? []) {
      const on = picked !== null && one.dataset.note!.split(' ').includes(String(picked));
      one.toggleAttribute('data-on', on);
      if (one.matches('.tp-mkb')) one.setAttribute('aria-pressed', String(on));
    }
  }, [picked, opened, text, columns, wires]);

  // 头一回排好：线长出来，理由跟着落下
  useLayoutEffect(() => {
    if (!wires || settled.current) return;
    settled.current = true;
    settleIn(page.current!);
    if (!canvas.current || !drawn.current) return;
    const stop = growVine(canvas.current, () => drawn.current, () => {
      growing.current = null;
      if (canvas.current && drawn.current) paintVine(canvas.current, drawn.current);
    });
    growing.current = stop;
  }, [wires]);
  useLayoutEffect(() => () => growing.current?.(), []);

  const unfold = useCallback((from: number) => setOpened((was) => new Set([...was, from])), []);
  const reason = useCallback(
    (nth: number) => <Reason key={nth} nth={nth} note={notes[nth]!} topic={topic?.id} now={today} onOpenTopic={onOpenTopic} onOpenUrl={onOpenUrl} />,
    [notes, topic, today, onOpenTopic, onOpenUrl],
  );
  const click = (event: MouseEvent) => {
    const note = noteAt(event.target);
    if (note !== null) setPicked(note === picked ? null : note);
  };
  const point = (event: PointerEvent, on: boolean) => {
    const note = noteAt(event.target);
    if (note === null) return;
    for (const one of page.current!.querySelectorAll(`[data-note~="${note}"]`)) one.toggleAttribute('data-hot', on);
  };
  /** 题目下面那排叶子、下面列着的另一份：点一下，滑到它在纸上的那一处 */
  const go = (note: number) => {
    setPicked(note);
    const rest = restAt(scroller.current!, spotOf(note));
    if (rest !== null) slideTo(scroller.current!, rest);
  };

  const current = picked === null ? undefined : { id: notes[picked]!.claim, checked: notes[picked]!.checked };
  const turn = (key: string) => (key === item.key ? props.onBack() : onOpenOriginal(key));
  const lit = new Set([item.key, ...sites.of(current)]);
  const list = <Sources of={item.key} {...{ items, sites, lit, onOpenUrl }} claim={current} now={today} onOpenOriginal={turn} />;
  const groups = STANDINGS.map((mark) => ({ mark, leaves: notes.flatMap((note, i) => (note.mark === mark ? [{ id: String(i), text: note.text }] : [])) }));
  const day = checkedOn(notes), tail = notes.length ? [{ text: day ? `${dateText(dayDate(day), today)}查证` : '未查证' }] : [];
  const gist = head?.verdict ? head.why : head?.summary;
  return (
    <div className="tp" ref={ref} data-columns={columns} data-fit={fit}>
      <div className="tp-scroll" ref={scroller}>
        {ready && (
          <div className="tp-in or" ref={page} onClick={click} onPointerOver={(event) => point(event, true)} onPointerOut={(event) => point(event, false)}>
            {columns === 3 && <canvas className="tp-vine" ref={canvas} aria-hidden />}
            {columns === 3 && (
              <div className="tp-left">
                <aside className="tp-src">{list}</aside>
              </div>
            )}
            {wires && columns > 1 && (
              <svg className="tp-thread or-wires" aria-hidden="true">
                {wires.map(({ note, d, x, y }) => (
                  <g key={note} data-note={note} data-mark={notes[note]?.mark}>
                    <path d={d} pathLength={1} />
                    <circle cx={x} cy={y} r={2.4} />
                  </g>
                ))}
              </svg>
            )}
            <article className="tp-art">
              {topic && (
                <button type="button" className="or-up part-focus" onClick={props.onBack}>
                  <Icon name="arrowLeft" size="sm" />
                  <span>{topic.name}</span>
                </button>
              )}
              <h1>
                <Words text={head?.verdict ?? head?.title ?? item.title} />
              </h1>
              {gist && <p className="tp-gist"><Spelled text={withDates(gist, today)} /></p>}
              <Sprigs groups={groups} tail={tail} picked={picked === null ? null : String(picked)} onGo={(id) => go(Number(id))} />
              {columns < 3 && <div className="tp-src-below">{list}</div>}
              <Sheet
                {...{ original, text, opened, onOpenUrl }}
                now={today}
                onUnfold={unfold}
                reason={columns === 1 ? reason : null}
                onOpenItem={() => onOpenItem(item, wordsAt(original, picked))}
              />
              {others.length > 0 && (
                <>
                  <h2>同一条收藏的其他条目</h2>
                  <ul className="tp-related">
                    {others.map((one) => (
                      <li key={one.id}>
                        <button type="button" className="part-focus" onClick={() => (one.onTree ? go(firstOf(one)) : props.onOpenEntry(one.id))}>
                          <b>{one.title}</b>
                          <span>{one.verdict ?? one.summary}</span>
                        </button>
                      </li>
                    ))}
                  </ul>
                </>
              )}
            </article>
            {columns > 1 && <aside className="tp-proof or-notes">{notes.map((_, i) => reason(i))}</aside>}
          </div>
        )}
      </div>
      <PageAsk size={size} at={askAt} />
    </div>
  );
}
