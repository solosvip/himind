// 底下的框（助手第 04 张）：哪一页都浮着。收着是一小条，⌘F、⇧⌘F、工具栏的放大镜、点它都打开；打几个字，上面当场列出收藏、知识库、提示词，
// ↑↓ 挑、回车打开，没挑回车去看全部。来源、分类、作者、收藏时间是框里的小胶囊，@ 开头只挑作者，# 开头只挑分类。
// 停在哪、多大在 place.ts，页面另有讲究的在 seat.ts，按住左边的放大镜能拖走（moved.ts）；列什么、回车做什么在 rows.ts，边打边找在 useFound.ts。
// 去哪一页由外壳做（onGo）：打开一条、看全部。用中文输入法打字时，选字的回车、删除键归输入法。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, useSyncExternalStore, type FormEvent, type KeyboardEvent, type ReactNode } from 'react';
import type { WindowShell } from '../../bridge';
import { closeCommandPalette } from '../../command-palette';
import { Icon } from '../../icons';
import { AddTag, isComposing, Keycap, liftToasts, Tag, tokenPx } from '../../parts';
import {
  addable, choose, dropLast, KIND_NAME, placeholder, prefixKind, searchWords, suggest, suggestionName,
  type Conditions, type PickData, type PickNames, type Suggestion,
} from '../../search';
import { useKeyText } from '../../shortcuts';
import { sourceById } from '../../sources';
import { bar, clearBar, endPick, enterBar, leaveBar, pickedOne, putQuery, startPick, typeInBar, useBar } from './bar';
import { BarChips } from './BarChips';
import { BarRow, OptionRow } from './BarRow';
import { keepMoved, moved, movedTo, type Moved } from './moved';
import { placeOf, settled, wideOf, type Place, type PlaceInput, type Sizes } from './place';
import { cycle, enterDoes, enterText, hintsOf, nothing, rowsOf, stepTo, suggestionKey, type Enter, type Row } from './rows';
import { seats, yielding } from './seat';
import { suggestionFace, suggestionIcon } from './suggestionLead';
import { useFound, type Found } from './useFound';
import './askBar.css';

/** 去哪：打开挑着的一行，或者去看全部 */
export type BarGo = { to: 'row'; row: Row; query: Conditions } | { to: 'list' | 'library' | 'prompts'; query: Conditions; found: Found | null };

export interface AskBarProps {
  shell: WindowShell;
  data: PickData;
  names: PickNames;
  /** 只收过一个来源时，搜全部是去哪个来源的那一页 */
  fallbackSource: string;
  /** 框停在哪一栏底下 */
  lane: PlaceInput['lane'];
  window: PlaceInput['window'];
  /** 这一栏底下钉着一条时抬高多少 */
  lift: number;
  /** 图片铺开看着的时候不出来 */
  away: boolean;
  onGo(go: BarGo): void;
}

const chosen = ({ source, category, author, time }: Conditions) => [source, category, author, time].some((one) => one !== null);

/** 拖开这么多才算拖，不然是点 */
const DRAG = 4;
/** 拖回平常停的地方这么近就吸回去 */
const SNAP = 28;
/** 窄到放不下胶囊和字，胶囊挪到上面那一排 */
const ROOMY = 480;
/** 后台只看前五百个字 */
const LONGEST = 500;
/** 按回车时还没问回来，最多等这么久 */
const WAIT = 400;

const sizesNow = (): Sizes => ({
  width: tokenPx('--ask-w'), height: tokenPx('--h-ask'), wide: tokenPx('--ask-w-on'), tall: tokenPx('--h-ask-on'), bottom: tokenPx('--ask-bottom'),
  margin: tokenPx('--sp-24'), edge: tokenPx('--sp-12'), top: tokenPx('--tb-band'), snap: SNAP,
});

export function AskBar({ shell, data, names, fallbackSource, lane, window: win, lift, away: hidden, onGo }: AskBarProps) {
  const { on, text, query, picking, turn } = useBar();
  const off = useSyncExternalStore(yielding.subscribe, yielding.get), away = hidden || (off && !on);
  const seat = useSyncExternalStore(seats.subscribe, seats.get), dragged = useSyncExternalStore(moved.subscribe, moved.get);
  const sizes = useMemo(sizesNow, []), toasts = useMemo(() => tokenPx('--toast-max-w') + tokenPx('--sp-24') * 2, []), key = useKeyText();
  const input = useRef<HTMLInputElement>(null), up = useRef<HTMLDivElement>(null);
  const [above, setAbove] = useState(0), [dragging, setDragging] = useState(false);

  const only = picking ?? prefixKind(text), q = text.trim(), list = suggest(text, picking, query, data);
  const words = useMemo(() => searchWords(only && !picking ? q.slice(1) : q), [q, only, picking]);
  const { shown, found, latest } = useFound({ shell, query, q, data, fallbackSource, on: on && !only });
  const hints = only ? [] : hintsOf(list), rows = only ? [] : rowsOf(shown, query, words);

  // 停在哪一样上：挑条件时是第几个（一直停着一个），平时记着是哪一样，后到的排到它前面也不把它挤走
  const typed = JSON.stringify([text, picking, query]);
  const [stop, setStop] = useState<{ typed: string; at: string | null; n: number }>({ typed: '', at: null, n: 0 });
  const here = stop.typed === typed ? stop : { at: null, n: 0 };
  const stay = (at: string | null, n = 0) => setStop({ typed, at, n });
  const hint = hints.find((one) => suggestionKey(one) === here.at), row = rows.find((one) => one.key === here.at);
  const ask = { query, q, picking: only !== null, on: hint ? 'hint' : row ? 'row' : null, semantic: data.semantic } as const;
  const enter = only && !list.length ? 'none' : enterDoes({ ...ask, found });

  const place = { sizes: { ...sizes, bottom: sizes.bottom + lift }, lane, window: win, on, above, seat }, at = placeOf({ ...place, moved: dragged });
  const wide = wideOf(place), roomy = wide >= ROOMY;

  useLayoutEffect(() => {
    if (!turn) return;
    input.current!.focus();
    input.current!.select();
  }, [turn]);
  // 上面列着的变了，框跟着长高变矮
  useLayoutEffect(() => {
    if (on && up.current!.offsetHeight !== above) setAbove(up.current!.offsetHeight);
  });
  // 右下角的提示条碰得到框时，往上让
  useEffect(() => {
    liftToasts(!away && at.left + at.width > win.width - toasts ? at.bottom + at.height + sizes.edge : 0);
  }, [at.left, at.width, at.bottom, at.height, win.width, away]);

  const pick = (one: Suggestion) => {
    pickedOne(choose(query, one));
    input.current!.focus();
  };
  const go = (to: BarGo) => {
    clearBar();
    input.current!.blur();
    onGo(to);
  };
  const open = (row: Row) => go({ to: 'row', row, query: { ...query, q } });
  const submit = async (event?: FormEvent) => {
    event?.preventDefault();
    if (only) return void (list[here.n] && pick(list[here.n]!));
    if (hint) return pick(hint);
    if (row) return open(row);
    if (enter === 'none') return input.current!.focus();
    const same = bar.get(), came = found ?? (await Promise.race([latest(), new Promise<null>((done) => setTimeout(done, WAIT, null))]));
    // 等的时候又打了字、关掉了：这一下不算
    if (bar.get() !== same) return;
    go({ to: enterDoes({ ...ask, found: came }) as Extract<Enter, 'list' | 'library' | 'prompts'>, query: { ...query, q }, found: came });
  };

  const press = (event: KeyboardEvent<HTMLInputElement>) => {
    if (isComposing(event.nativeEvent)) return;
    const { selectionStart, selectionEnd } = event.currentTarget, way = { ArrowDown: 1, ArrowUp: -1 }[event.key] as 1 | -1 | undefined;
    if (way && only) stay(null, cycle(here.n, way, list.length));
    else if (way) stay(stepTo(here.at, way, hints.map(suggestionKey), rows.map((one) => one.key)));
    else if (event.key === 'Enter') void submit();
    else if (event.key === 'Escape') {
      event.stopPropagation();
      if (picking) endPick();
      else {
        clearBar();
        input.current!.blur();
      }
    } else if (event.key === 'Backspace' && selectionStart === 0 && selectionEnd === 0) {
      const less = picking ? null : dropLast(query);
      if (picking) endPick();
      else if (less) putQuery(less);
      else return;
    } else return;
    event.preventDefault();
  };

  const grip = useGrip({ at, place, onDrag: setDragging, onTap: () => input.current!.focus() });
  const chips = <BarChips query={query} data={data} names={names} onChange={(next) => { putQuery(next); input.current!.focus(); }} />;
  const adds = addable(query, data), now = new Date();
  const top = (!only || picking) && (adds.length > 0 || hints.length > 0 || (!roomy && chosen(query)));
  const upper = (
    <>
      {top && (
        <div className="askbar-adds">
          {!roomy && chips}
          {hints.map((one) => (
            <span
              key={suggestionKey(one)}
              className="askbar-hint"
              data-hi={one === hint || undefined}
              data-content={one.kind === 'author' || one.kind === 'category' ? '' : undefined}
            >
              <Tag icon={suggestionIcon(one)} lead={suggestionFace(one)} keepFocus onClick={() => pick(one)}>{suggestionName(one)}</Tag>
            </span>
          ))}
          {adds.map((kind) => (
            <AddTag key={kind} pressed={picking === kind} keepFocus onClick={() => { (picking === kind ? endPick : startPick)(kind); input.current!.focus(); }}>
              {KIND_NAME[kind]}
            </AddTag>
          ))}
        </div>
      )}
      {only && (
        <div className="askbar-list" role="listbox" aria-label={KIND_NAME[only]}>
          {list.map((one, n) => (
            <OptionRow key={suggestionKey(one)} one={one} words={words} hi={n === here.n} onPick={() => pick(one)} onHover={() => stay(null, n)}
              where={one.kind === 'author' ? (sourceById(one.source)?.name ?? '') : ''} />
          ))}
          {!list.length && <p className="askbar-none">没有匹配的{KIND_NAME[only]}</p>}
        </div>
      )}
      {rows.length > 0 && (
        <div className="askbar-list" role="listbox" aria-label="搜索结果">
          {rows.map((one) => (
            <BarRow key={one.key} row={one} words={words} now={now} hi={one === row} onPick={() => open(one)} onHover={() => stay(one.key)} />
          ))}
        </div>
      )}
      {!only && !hints.length && shown && nothing(shown, query, q, data.semantic) && <p className="askbar-none">没有匹配的内容</p>}
    </>
  );
  // 收起来的时候，上面那些跟着淡出去再拿掉
  const last = useRef<ReactNode>(null);
  if (on) last.current = upper;

  return (
    <form
      className="askbar"
      role="search"
      style={{ left: at.left, bottom: at.bottom, width: at.width, height: at.height }}
      data-on={on || undefined}
      data-round={at.round || undefined}
      data-away={away || undefined}
      data-drag={dragging || undefined}
      data-typed={text || undefined}
      onSubmit={submit}
      onBlur={(event) => {
        // 切到别的窗口去了，回来接着打
        if (document.hasFocus() && !event.currentTarget.contains(event.relatedTarget)) leaveBar();
      }}
    >
      <div className="askbar-up" ref={up} style={{ width: wide }} inert={!on}>{last.current}</div>
      <div className="askbar-line">
        <span className="askbar-grip" data-tip={at.round ? '搜索全部内容' : undefined} {...grip}><Icon name="search" size="md" /></span>
        {on && roomy && <span className="askbar-chips">{chips}</span>}
        <input
          ref={input}
          aria-label="搜索关键词"
          spellCheck={false}
          autoComplete="off"
          value={text}
          placeholder={placeholder(query, picking, names)}
          maxLength={LONGEST}
          onFocus={() => {
            closeCommandPalette();
            enterBar();
          }}
          onChange={(event) => typeInBar(event.target.value)}
          onKeyDown={press}
        />
        {on ? <span className="askbar-does">{enterText(enter, { q, found, semantic: data.semantic })}</span> : <Keycap>{key('findAll')}</Keycap>}
        <button className="askbar-go part-focus" aria-label="搜索" tabIndex={-1} disabled={enter === 'none'} onMouseDown={(event) => event.preventDefault()}>
          <Icon name="up" size="sm" />
        </button>
      </div>
    </form>
  );
}

interface GripOptions {
  /** 现在停在哪 */
  at: Place;
  place: Omit<PlaceInput, 'moved'>;
  onDrag(on: boolean): void;
  onTap(): void;
}

/** 按住放大镜：拖开了是挪框，没拖开是点进框里 */
function useGrip({ at, place, onDrag, onTap }: GripOptions) {
  const held = useRef<{ x: number; y: number; middle: number; bottom: number; to: Moved | null } | null>(null);
  return {
    // 光标留在框里
    onMouseDown: (event: React.MouseEvent) => event.preventDefault(),
    onPointerDown(event: React.PointerEvent) {
      if (event.button) return;
      event.currentTarget.setPointerCapture(event.pointerId);
      held.current = { x: event.clientX, y: event.clientY, middle: at.left + at.width / 2, bottom: at.bottom, to: null };
    },
    onPointerMove(event: React.PointerEvent) {
      const hold = held.current;
      if (!hold) return;
      const x = event.clientX - hold.x, y = event.clientY - hold.y;
      if (!hold.to && Math.hypot(x, y) < DRAG) return;
      if (!hold.to) onDrag(true);
      hold.to = movedTo(hold.middle + x, hold.bottom - y, place.window.width);
      moved.set(hold.to);
    },
    onPointerUp() {
      const to = held.current?.to;
      held.current = null;
      onDrag(false);
      if (to) keepMoved(settled(to, place));
      else onTap();
    },
    onPointerCancel() {
      held.current = null;
      onDrag(false);
      keepMoved(moved.get());
    },
  };
}
