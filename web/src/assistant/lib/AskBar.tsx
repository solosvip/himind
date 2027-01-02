// 底下的框（助手第 04、05 张）：哪一页都浮着。收着是一小条，⌘F、⇧⌘F、⌘J、工具栏的放大镜、点它都打开。
// 打几个字，上面当场列出收藏、知识库、提示词，↑↓ 挑、回车打开，没挑回车去看全部；打一句话，回车交给助手，⌘↩ 是另一种（ways.ts）。
// 说过的话展开着时是一段聊天（TalkPane.tsx）。来源、分类、作者、收藏时间是框里的小胶囊，@ 开头只挑作者，# 开头只挑分类。
// 停在哪、多大在 place.ts，页面另有讲究的在 seat.ts，按住左边能拖走（useGrip.ts），展开着能拉高拉宽（Edges.tsx）；列什么、回车做什么在 rows.ts，边打边找在 useFound.ts。
// 去哪一页由外壳做（onGo、onOpen）：打开一条、看全部。用中文输入法打字时，选字的回车、删除键归输入法。
import {
  useEffect, useLayoutEffect, useMemo, useRef, useState, useSyncExternalStore, type CSSProperties, type FormEvent, type KeyboardEvent, type ReactNode,
} from 'react';
import type { AssistantDeed, AssistantKeep, AssistantNote, AssistantPlace, AssistantRef, DeedChoice, WindowShell } from '../../bridge';
import { closeCommandPalette } from '../../command-palette';
import { Icon } from '../../icons';
import { isComposing, liftToasts, openMenu, showToast, tokenPx, useStable } from '../../parts';
import {
  addable, choose, dropLast, placeholder, prefixKind, searchWords, suggest, type Conditions, type PickData, type PickNames, type Suggestion,
} from '../../search';
import { dateText } from '../../shared';
import { useKeyText } from '../../shortcuts';
import { copiedAnswer, doingText, endText, soleUndo } from './answer';
import {
  bar, clearBar, dropQuote, endPick, enterBar, foldBar, keepTaken, leaveBar, openTalk, pickedOne, putQuery, saidBar, startPick, typeInBar, useBar,
  type Quoted,
} from './bar';
import { wrotePage } from './after';
import { BarChips } from './BarChips';
import { BarEnd } from './BarEnd';
import { BarUpper, OTHER, sayKey } from './BarUpper';
import { Edges } from './Edges';
import { countOf, handed, sendOf, useFilled } from './formPicks';
import { hintsFor, type Where } from './hints';
import { moved } from './moved';
import { heightOf, placeOf, wideOf, type PlaceInput, type Sizes } from './place';
import type { Edge } from './pull';
import { cycle, hintsOf, nothing, rowsOf, stepTo, suggestionKey, type Row } from './rows';
import { SayLine } from './SayLine';
import { seats, yielding } from './seat';
import { keepSized, sized } from './sized';
import { TalkPane } from './TalkPane';
import { running } from './talkData';
import { useFound, type Found } from './useFound';
import { useGrip } from './useGrip';
import { useTalk, type TalkAround } from './useTalk';
import { doesText, justAsks, narrowedTo, waysOf, type Does } from './ways';
import './askBar.css';
import './talk.css';

/** 去哪：打开挑着的一行，或者去看全部 */
export type BarGo = { to: 'row'; row: Row; query: Conditions } | { to: 'list' | 'library' | 'prompts'; query: Conditions; found: Found | null };

export interface AskBarProps extends Omit<TalkAround, 'onBatch'> {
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
  /** 窗口里正开着什么：说一句的时候一起交给助手 */
  showing: AssistantPlace;
  /** 正看着的那一批改动里写好的几处标注，跟下一句一起交过去 */
  notes: readonly AssistantNote[];
  /** 停在能整批做的那两页 */
  where: Where;
  onGo(go: BarGo): void;
  /** 一回整理整个撤掉了：写好的那一页可能也没了 */
  onUndone(pages: readonly AssistantRef[]): void;
  /** 没选模型：当场问用哪个，选好了再说一回 */
  onChoose(at: HTMLElement, again: () => void): void;
}

/** 拖回平常停的地方这么近就吸回去 */
const SNAP = 28;
/** 窄到放不下胶囊和字，胶囊挪到上面那一排 */
const ROOMY = 504;
/** 后台只看前五百个字；一句话能长得多 */
const LONGEST = 20_000;
/** 按回车时还没问回来，最多等这么久 */
const WAIT = 400;
/** 收着时那一行写得下的，再长也看不见 */
const SEEN = 120;

/** 选中的字、它在哪一段哪一句，写进「他正看着什么」里：说的是它，不是主题页上点着的那一句 */
function placed(showing: AssistantPlace, quote: Quoted | null): AssistantPlace {
  if (!quote) return showing;
  const { claim: _, ...rest } = showing, { text, passage, claim } = quote;
  return { ...rest, quote: text, ...(passage && { passage }), ...(claim && { claim }) };
}

const sizesNow = (): Sizes => ({
  width: tokenPx('--ask-w'), height: tokenPx('--h-ask'), wide: tokenPx('--ask-w-on'), tall: tokenPx('--h-ask-on'), bottom: tokenPx('--ask-bottom'),
  margin: tokenPx('--sp-12'), edge: tokenPx('--sp-12'), snap: SNAP,
  top: tokenPx('--win-inset') + tokenPx('--block-inset') + tokenPx('--tb-band') + tokenPx('--sp-12'),
  least: { width: tokenPx('--ask-min-w'), height: tokenPx('--ask-min-h') }, share: tokenPx('--ask-share'),
});
/** 右下角的提示条：占多宽、多高 */
const toastNow = () => ({ width: tokenPx('--toast-max-w') + tokenPx('--sp-24') * 2, height: tokenPx('--h-toast') });

export function AskBar({
  shell, data, names, fallbackSource, showing, notes, where, spot, here: open, onOpen, onGoing, onGo, onUndone, onChoose, ...around
}: AskBarProps) {
  const { lane, window: win, lift, away: hidden } = around;
  const { on, text, query, picking, talk, quote, seek, turn, keep } = useBar();
  const { lines, past, fresh, sending, talks } = useTalk(shell, { spot, here: open, onBatch: !!showing.edit, onOpen, onGoing });
  const big = on || talk, line = running({ lines }), busy = sending || line !== null;
  // 上一句还在答：写好的先等着，答完再带。⌘F 叫开的是来搜，这一回不带
  const noted = notes.length > 0 && !seek && !busy, talking = talk || quote !== null || noted;
  // 助手摆着一屏等他点：回车是把点好的交出去，打的一句跟着去
  const asking = busy || noted || quote !== null ? null : (lines.findLast((one) => one.form)?.form ?? null), filling = talk && asking !== null;
  const filled = useFilled(asking), ticked = filling ? countOf(asking, filled) : 0;
  const off = useSyncExternalStore(yielding.subscribe, yielding.get), away = (hidden || off) && !big;
  const seat = useSyncExternalStore(seats.subscribe, seats.get), dragged = useSyncExternalStore(moved.subscribe, moved.get);
  const sizes = useMemo(sizesNow, []), toast = useMemo(toastNow, []), key = useKeyText(), size = useSyncExternalStore(sized.subscribe, sized.get);
  const input = useRef<HTMLInputElement>(null), up = useRef<HTMLDivElement>(null), form = useRef<HTMLFormElement>(null);
  const [above, setAbove] = useState(0), [dragging, setDragging] = useState(false), [pulling, setPulling] = useState<Edge | null>(null);

  const only = talking ? null : (picking ?? prefixKind(text)), q = text.trim(), list = talking ? [] : suggest(text, picking, query, data);
  const words = useMemo(() => searchWords(only && !picking ? q.slice(1) : q), [q, only, picking]);
  const saying = justAsks({ q, query, talking });
  const { shown, found, latest } = useFound({ shell, query, q, data, fallbackSource, on: on && !only && !saying });
  const hints = only || saying ? [] : hintsOf(list), rows = only || saying ? [] : rowsOf(shown, query, words);
  const idle = big && !busy && !noted && !q && !only && !narrowedTo(query) && (quote !== null || !talk || !lines.length);
  const says = idle ? hintsFor(placed(showing, quote), where) : [];

  // 停在哪一样上：挑条件时是第几个（一直停着一个），平时记着是哪一样，后到的排到它前面也不把它挤走
  const typed = JSON.stringify([text, picking, query]);
  const [stop, setStop] = useState<{ typed: string; at: string | null; n: number }>({ typed: '', at: null, n: 0 });
  const here = stop.typed === typed ? stop : { at: null, n: 0 };
  const stay = (at: string | null, n = 0) => setStop({ typed, at, n });
  const hint = hints.find((one) => suggestionKey(one) === here.at), row = rows.find((one) => one.key === here.at);
  const said = says.find((one) => sayKey(one) === here.at);
  const asked = { query, q, picking: only !== null, on: hint ? 'hint' : row ? 'row' : null, semantic: data.semantic, talking, noted, filling } as const;
  const ways = waysOf({ ...asked, found }), other = ways.other === 'ask' && busy ? null : ways.other, onOther = other !== null && here.at === OTHER;
  const enter: Does = only && !list.length ? 'none' : said ? 'ask' : onOther ? other : ways.enter, able = enter !== 'none' && !(enter === 'ask' && busy);

  const telling = busy || fresh !== null, held = { ...sizes, bottom: sizes.bottom + lift };
  const place = { sizes: held, lane, window: win, on: big, talk, sized: size, above, seat, telling,
    tall: filling || (talk && !busy && !!lines.at(-1)?.replies) };
  const at = placeOf({ ...place, moved: dragged }), { fixed, most } = heightOf(place);
  const wide = wideOf(place), roomy = wide >= ROOMY, chosen = narrowedTo(query) || quote !== null || noted || ticked > 0;

  useLayoutEffect(() => {
    if (!turn) return;
    input.current!.focus();
    input.current!.select();
  }, [turn]);
  // 收起来了、话交出去了：光标不留在框里
  useLayoutEffect(() => {
    if (!on && document.activeElement === input.current) input.current!.blur();
  }, [on]);
  // 上面列着的变了，框跟着长高变矮
  useLayoutEffect(() => {
    if (big && up.current!.offsetHeight !== above) setAbove(up.current!.offsetHeight);
  });
  // 右下角的提示条碰得到框时，往上让；框高到上面放不下它了，就停在打字那一行上面
  useEffect(() => {
    const above = at.bottom + at.height + sizes.edge, over = above + toast.height > win.height - sizes.top;
    liftToasts(!away && at.left + at.width > win.width - toast.width ? (over ? at.bottom + sizes.tall + sizes.edge : above) : 0);
  }, [at.left, at.width, at.bottom, at.height, win.width, win.height, away]);
  // 展开就算看过了；打开过一回框的，收起来也不再写它
  useEffect(() => {
    if (talk) talks.seen();
    else if (on && fresh !== null) return talks.seen;
  }, [on, talk, fresh]);
  useEffect(() => void (big && talks.look()), [big]);

  const pick = (one: Suggestion) => {
    pickedOne(choose(query, one));
    input.current!.focus();
  };
  const go = (to: BarGo) => {
    clearBar();
    onGo(to);
  };
  const openRow = (one: Row) => go({ to: 'row', row: one, query: { ...query, q } });
  const say = useStable(async (words: string, about: Quoted | null = quote, along: readonly AssistantNote[] = noted ? notes : []) => {
    const reply = await talks.say(words, placed(showing, about), spot, along), now = bar.get().text.trim();
    if (reply.ok) return void ((!now || now === words) && saidBar());
    const go = form.current!.querySelector<HTMLElement>('.askbar-go') ?? input.current!;
    if (reply.reason === 'unset') return onChoose(go, () => void say(words, about, along));
    showToast(reply.reason === 'offline' ? '无法连接后台，未能发送' : `未能发送：${reply.message}`, { icon: 'alert' });
  });
  /** 一起整理这几条、交出点好的一屏：没选模型、没连上的和说一句一样 */
  const trouble = (reply: { reason: string; message: string }, again: () => void) => {
    if (reply.reason === 'unset') return onChoose(form.current!.querySelector<HTMLElement>('.askbar-send, .askbar-go') ?? input.current!, again);
    showToast(reply.reason === 'offline' ? '无法连接后台，未能开始整理' : `未能开始整理：${reply.message}`, { icon: 'alert' });
  };
  const begun = useRef('');
  const begin = useStable(async (to: AssistantKeep) => {
    const mine = JSON.stringify(to);
    // 手快又按了一下：正在看的就是这几条
    if (begun.current === mine && (busy || talks.get().sending)) return;
    begun.current = mine;
    const reply = await talks.keep(to.items, spot, to.topic);
    if (reply.ok) return;
    begun.current = '';
    trouble(reply, () => void begin(to));
  });
  useEffect(() => {
    if (!keep) return;
    keepTaken();
    void begin(keep);
  }, [keep]);
  const hand = async (words: string) => {
    // 手快连点两下：这一屏已经交出去了，画面还没换
    if (talks.get().sending) return;
    const reply = await talks.fill(asking!.id, handed(asking!, filled), words, spot);
    if (reply.ok) saidBar();
    else trouble(reply, () => void hand(words));
  };
  const search = (does: Does, came: Found | null) => go({ to: does === 'library' || does === 'prompts' ? does : 'list', query: { ...query, q }, found: came });
  /** 回车以外的另一种 */
  const swap = () => (other === 'ask' ? say(q) : other === 'fill' ? hand(q) : other && search(other, found));
  const submit = async (event?: FormEvent) => {
    event?.preventDefault();
    if (only) return void (list[here.n] && pick(list[here.n]!));
    if (hint) return pick(hint);
    if (row) return openRow(row);
    if (enter === 'none') return input.current!.focus();
    if (onOther) return void swap();
    if (enter === 'fill') return hand(q);
    if (enter === 'ask') return busy || talks.get().sending ? undefined : say(said ?? q);
    const same = bar.get(), came = found ?? (await Promise.race([latest(), new Promise<null>((done) => setTimeout(done, WAIT, null))]));
    // 等的时候又打了字、关掉了：这一下不算
    if (bar.get() !== same) return;
    const does = waysOf({ ...asked, found: came }).enter;
    if (does === 'ask' && !busy) return say(q);
    search(does, came);
  };

  const press = (event: KeyboardEvent<HTMLInputElement>) => {
    if (isComposing(event.nativeEvent)) return;
    const { selectionStart, selectionEnd } = event.currentTarget, way = { ArrowDown: 1, ArrowUp: -1 }[event.key] as 1 | -1 | undefined;
    if (way && only) stay(null, cycle(here.n, way, list.length));
    else if (way) stay(stepTo(here.at, way, hints.map(suggestionKey), [...rows.map((one) => one.key), ...says.map(sayKey)], other ? [OTHER] : []));
    else if (event.key === 'Enter') void (event.metaKey ? swap() : submit());
    else if (event.key === 'Escape') {
      event.stopPropagation();
      if (picking) endPick();
      else if (talk) foldBar();
      else clearBar();
    } else if (event.key === 'Backspace' && selectionStart === 0 && selectionEnd === 0) {
      const less = picking ? null : dropLast(query);
      if (picking) endPick();
      else if (quote !== null) dropQuote();
      else if (less) putQuery(less);
      else return;
    } else return;
    event.preventDefault();
  };

  const older = (from: HTMLElement) =>
    openMenu(from, past.map((one) => ({ label: one.said, value: dateText(one.at, new Date()), onSelect: () => void reopen(one.id) })), { align: 'end' });
  const reopen = async (id: number) => {
    const reply = await talks.reopen(id);
    if (!reply.ok) showToast(reply.reason === 'offline' ? '无法连接后台，未能打开这段聊天' : `未能打开这段聊天：${reply.message}`, { icon: 'alert' });
  };
  const again = useStable((one: (typeof lines)[number]) =>
      void (one.keep ? begin(one.keep) : say(one.said, one.quote === null ? null : { text: one.quote }, one.notes ?? [])));
  // 手快连点两下：头一句已经交出去了
  const reply = useStable((words: string) => void (busy || talks.get().sending || say(words)));
  const undo = useStable(async ({ id }: Pick<(typeof lines)[number], 'id'>) => {
    const reply = await talks.undo(id);
    if (!reply.ok) return void showToast(reply.reason === 'offline' ? '无法连接后台，未能撤销' : `未能撤销：${reply.message}`, { icon: 'alert' });
    const line = lines.find((one) => one.id === id);
    if (line && wrotePage(line)) onUndone(line.refs);
  });
  const copy = useStable((one: (typeof lines)[number]) => {
    shell.copyText(copiedAnswer(one));
    showToast('已复制', { icon: 'copy' });
  });
  const show = useStable(onOpen), going = useStable(onGoing);
  const act = useStable(async ({ id }: AssistantDeed, choice: DeedChoice) => {
    const reply = await talks.pick(id, choice);
    if (!reply.ok) showToast(reply.reason === 'offline' ? '无法连接后台，操作未完成' : reply.message, { icon: 'alert' });
  });

  const grip = useGrip({ at, place, onDrag: setDragging, onTap: () => input.current!.focus() });
  const waiting = noted ? notes.length : 0;
  const chips = <BarChips {...{ query, quote, data, names, ticked }} noted={waiting} onChange={(next) => { putQuery(next); input.current!.focus(); }} />;
  const upper = (
    <>
      {talk && (
        <TalkPane {...{ lines, grip }} full={size.full} onFull={() => keepSized({ ...size, full: !size.full })}
          here={open} onOpen={show} older={past.length > 0} onAgain={again} onReply={reply} onUndo={undo} onCopy={copy} onPick={act}
          onGoing={going} onOlder={older} onFold={foldBar} onRenew={() => { void talks.renew(); input.current!.focus(); }} />
      )}
      <BarUpper
        {...{ words, picking, hints, only, rows, says, other, q }}
        chips={!roomy && chosen && (!only || picking) && chips}
        adds={(only && !picking) || saying ? [] : addable(query, data)}
        options={list}
        none={!only && !hints.length && shown !== null && !saying && nothing(shown, query, q, data.semantic)}
        at={here.at}
        n={here.n}
        onStay={stay}
        onPick={pick}
        onAdd={(kind) => { (picking === kind ? endPick : startPick)(kind); input.current!.focus(); }}
        onOpen={openRow}
        onSay={(one) => void say(one)}
        onOther={() => void swap()}
      />
    </>
  );
  // 收起来的时候，上面那些照原来的大小跟着淡出去再拿掉
  const last = useRef<{ upper: ReactNode; talk?: true; style: CSSProperties }>({ upper: null, style: { width: wide } });
  const tallest = fixed === null ? { maxHeight: most - sizes.tall } : { height: fixed - sizes.tall };
  if (big) last.current = talk ? { upper, talk, style: { width: wide, ...tallest } } : { upper, style: { width: wide } };

  const ended = lines.find((one) => one.id === fresh), sole = ended ? soleUndo(ended) : null, plain = placeholder(query, picking, names);
  const grey = noted ? '可以直接发送'
    : filling ? (ticked ? '还可以补充一句' : '选项不合适，可以自己写')
    : picking || narrowedTo(query) ? plain
    : quote !== null ? '就选中的内容提问'
    : talk ? (lines.at(-1)?.replies && !busy ? '也可以自己写' : lines.length ? '继续提问' : '输入问题')
    : busy ? doingText(line ?? { doing: { kind: 'think', what: null, report: null } })
    : !on && ended ? endText(ended).slice(0, SEEN)
    : plain;

  return (
    <form
      ref={form}
      className="askbar"
      role="search"
      style={{ left: at.left, bottom: at.bottom, width: at.width, height: at.height }}
      data-on={big || undefined}
      data-open={talk || undefined}
      data-busy={busy || undefined}
      data-round={at.round || undefined}
      data-away={away || undefined}
      data-drag={pulling ?? (dragging || undefined)}
      data-typed={text || undefined}
      onSubmit={submit}
      onFocus={({ target }) => {
        // 菜单关掉，焦点还到了按钮上：接着打字
        if (target.matches('.askbar-go')) input.current!.focus();
      }}
      onBlur={({ currentTarget, relatedTarget }) => {
        // 切到别的窗口去了，回来接着打；从框里点开的菜单也算在框里
        if (document.hasFocus() && !currentTarget.contains(relatedTarget) && !relatedTarget?.closest('.menu')) leaveBar();
      }}
    >
      <i className="askbar-haze" />
      <div className="askbar-body">
        <div className="askbar-up" ref={up} style={last.current.style} data-talk={last.current.talk} inert={!big}>{last.current.upper}</div>
        <div className="askbar-line">
          <span className="askbar-grip" {...grip} data-tip={at.round ? (noted ? `${waiting} 处标注，${grey}` : grey) : undefined}>
            <Icon name="reply" size="md" />
          </span>
          {(big ? roomy : noted) && <span className="askbar-chips">{chips}</span>}
          <span className="askbar-field">
            <input
              ref={input}
              aria-label="搜索或提问"
              spellCheck={false}
              autoComplete="off"
              value={text}
              placeholder={grey}
              maxLength={LONGEST}
              onFocus={() => {
                closeCommandPalette();
                enterBar();
              }}
              onChange={(event) => typeInBar(event.target.value)}
              onKeyDown={press}
            />
            <SayLine text={grey} />
          </span>
          <BarEnd
            {...{ big, busy, able, noted }}
            more={!talk && !q && !chosen && !picking && lines.length + past.length > 0}
            does={doesText(enter, busy, { q, found, semantic: data.semantic })}
            asks={enter === 'ask'}
            send={enter === 'fill' ? sendOf(asking!, filled, q) : null}
            shortcut={key('ask')}
            onUndo={big || noted || !ended ? null : ended.undo === 'can' ? () => void undo(ended) : sole && (() => void act(sole, 'undo'))}
            onMore={openTalk}
            onStop={() => void talks.stop()}
          />
        </div>
      </div>
      <i className="askbar-glow" />
      {talk && <Edges at={at} place={{ ...place, moved: dragged }} step={sizes.margin * 2} pulling={pulling} onPull={setPulling} />}
    </form>
  );
}
