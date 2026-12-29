// 文字那一类（提示词第 04 张）：没有画面，让题目撑起来。左边一列题目，指着哪条，右边（TextPane）就读哪条；点题目就是复制它，全文上扫过一道。
// 合集（第 07 张）在左边占一行，点它在下面摊开；停在它上，右边是它的目录（BundlePane）。
// 正读着哪条、停在哪个合集记在 promptView 的 open 里（useReading）：离开这一页再回来、收放侧栏、来了新的，读的还是它。
// 怎么滚、右边那一栏长到哪在 deskScroll，怎么算指着一条在 pointing。
import { useImperativeHandle, useLayoutEffect, useMemo, useRef, useState, type FocusEvent, type ReactNode } from 'react';
import type { Prompt } from '../../bridge';
import { recallPlace, rememberPlace } from '../../long-list';
import { layerOpen, scrollParent } from '../../parts';
import { bundleOf, fillIn, fillsIn, narrowed, type Fills } from '../../prompts';
import { BundlePane } from './BundlePane';
import { saidOf } from './Coming';
import { useCopied } from './Copied';
import { DeskScroll } from './deskScroll';
import { bundleKey, keyOf, openOf, type Entry } from './entries';
import type { KindWallProps } from './KindWall';
import { usePointing } from './pointing';
import { toFirstHit, useBoxAt } from './SideParts';
import { sweep } from './sweep';
import { Name, SetName } from './TextNames';
import { TextPane } from './TextPane';
import { useReading } from './useReading';
import { useTidy } from './useTidy';
import { EMPTY } from './wallPlan';
import './textDesk.css';

const NONE: Fills = {};
const rowAt = (root: HTMLElement, row: string) => root.querySelector<HTMLElement>(`[data-row="${CSS.escape(row)}"]`);

export function TextDesk({ prompts, shelves, coming, width, high, terms, asked, resizing, resume, place, acts, ref }: KindWallProps) {
  const { store, view } = prompts, { groups, stops, reading } = useReading(prompts, shelves, coming);
  const text = useBoxAt(), root = useRef<HTMLDivElement>(null);
  const scroll = useRef<DeskScroll | null>(null), [said, say] = useCopied(), [copied, setCopied] = useState<{ id: number } | null>(null);
  /** 换的那一行本来就在眼前（鼠标指着换的，收起合集停回它那一行的），不用让它露出来 */
  const seen = useRef(false), back = useRef(resume), readPlace = `${place}/全文`;
  /** 点了目录里的一条：合集一摊开就让它露出来；turning：正在摊开、收起的那个合集 */
  const showing = useRef<string | null>(null), turning = useRef<string | null>(null);
  useTidy(prompts, shelves);

  const read = (open: number | string, inSight: boolean) => {
    if (reading && open === openOf(reading)) return;
    seen.current = inSight;
    store.set({ open });
  };
  /** 右边那一栏要换掉了：停在里面的焦点先交给左边这一列 */
  const letFocus = () => {
    if (text.box.current?.contains(document.activeElement)) rowAt(root.current!, reading!.key)?.focus({ preventScroll: true });
  };
  /** 只复制，正读着谁不变：目录里的一条 */
  const copyOnly = (prompt: Prompt) => {
    acts.onCopy(prompt);
    say();
    setCopied({ id: prompt.id });
  };
  const copy = (prompt: Prompt) => {
    pointing.cancel();
    copyOnly(prompt);
    read(prompt.id, true);
  };
  const step = (by: 1 | -1) => {
    // 正在收起的合集，里面的已经不算：刚收起就按 ↓，是到它后面那条，不又钻回去把它摊开
    const left = stops.filter(({ prompt }) => !turning.current || !prompt || bundleOf(prompt) !== turning.current);
    const next = left[left.findIndex((one) => one.key === reading?.key) + by];
    pointing.cancel();
    if (next) {
      letFocus();
      read(openOf(next)!, false);
    }
    return reading !== null;
  };
  const turn = async (bundle: string, on: boolean) => {
    if (turning.current || store.get().spread.includes(bundle) === on) return;
    turning.current = bundle;
    pointing.cancel();
    // 正读着里面的一条时收起：停回合集自己那一行
    if (on || (reading?.prompt && bundleOf(reading.prompt) === bundle)) {
      letFocus();
      read(bundle, true);
    }
    if (on) scroll.current?.spread(bundleKey(bundle));
    else await scroll.current?.gather(bundleKey(bundle));
    turning.current = null;
    store.spread(bundle, on);
  };
  const pick = (prompt: Prompt) => {
    letFocus();
    showing.current = keyOf(prompt.id);
    store.spread(bundleOf(prompt)!, true);
    read(prompt.id, false);
  };
  const latest = useRef({ read, copy, step, turn, stops, reading, store, view });
  latest.current = { read, copy, step, turn, stops, reading, store, view };
  const pointing = usePointing(() => layerOpen() || (scroll.current?.busy ?? false), (row) => {
    const one = stops.find((each) => each.key === row);
    if (one) read(openOf(one)!, true);
  });
  const calls = useMemo(() => ({
    copy: (prompt: Prompt) => latest.current.copy(prompt),
    /** 点了它那一行 */
    tap(bundle: string, on: boolean) {
      latest.current.read(bundle, true);
      void latest.current.turn(bundle, on);
    },
  }), []);

  useLayoutEffect(() => {
    const el = root.current!, area = scrollParent(el);
    if (!area) return;
    const made = (scroll.current = new DeskScroll(el, area, {
      place, resume,
      pane: () => (text.box.current ? { pane: text.box.current.parentElement!, box: text.box.current } : null),
      onShelf(key) {
        const { store, view } = latest.current;
        if (key !== view.at) store.set({ at: key });
      },
    }));
    return () => {
      made.quit();
      scroll.current = null;
    };
  }, []);
  useLayoutEffect(() => {
    scroll.current?.lay(asked, resizing, showing.current);
    showing.current = null;
  }, [groups, asked, width, high]);

  // 换了一条：看不见的滚到看得见，全文从头读起；搜着的，头一处搜到的露出来
  useLayoutEffect(() => {
    const box = text.box.current, first = back.current, inSight = seen.current, going = view.aim;
    back.current = seen.current = false;
    if (!reading || !box) return;
    scroll.current?.fit();
    // 离开这一页再回来：滚到哪照原来的，全文也接着上回读到的地方
    const left = first ? recallPlace(readPlace) : null;
    if (left && left !== 'top' && left.key === reading.key) box.scrollTop = left.offset;
    else toFirstHit(box);
    rememberPlace(readPlace, { key: reading.key, offset: box.scrollTop });
    const row = rowAt(root.current!, reading.key);
    if (row && root.current!.firstElementChild!.contains(document.activeElement)) row.focus({ preventScroll: true });
    // 去一组的，由去的那一下滚
    if (!inSight && !(going ? 'shelf' in going : first)) scroll.current?.reveal(reading.key);
  }, [reading?.key, asked]);
  useLayoutEffect(() => {
    if (copied && copied.id === reading?.prompt?.id) sweep([text.run.current]);
  }, [copied]);

  useImperativeHandle(ref, () => ({
    toShelf: (key, jump) => scroll.current?.toShelf(key, jump),
    moved: () => scroll.current?.fit(),
    step: (by) => latest.current.step(by),
    move: (by) => latest.current.step(by),
    turn: (bundle, on) => latest.current.turn(bundle, on),
    toBundle: (bundle) => scroll.current?.reveal(bundleKey(bundle)),
    play: () => false,
    fold: async () => undefined,
    copy() {
      const { reading, copy } = latest.current;
      if (reading?.prompt) copy(reading.prompt);
      return Boolean(reading?.prompt);
    },
  }), []);

  const onFocus = (event: FocusEvent) => {
    const row = event.target.closest<HTMLElement>('[data-row]')?.dataset.row, one = stops.find((each) => each.key === row);
    if (one && event.target.matches(':focus-visible')) read(openOf(one)!, false);
  };
  const saidOne = said && copied ? copied.id : null;
  const onRead = (offset: number) => reading && rememberPlace(readPlace, { key: reading.key, offset });
  const rowOf = ({ key, prompt, bundle, coming: one, spread }: Entry): ReactNode => {
    const its = { row: key, on: key === reading?.key };
    if (prompt) return <Name key={key} {...its} prompt={prompt} terms={terms} said={prompt.id === saidOne} onCopy={calls.copy} />;
    if (bundle) return <SetName key={key} {...its} bundle={bundle} spread={spread !== undefined} onTurn={calls.tap}>{spread?.map(rowOf)}</SetName>;
    return one && <p key={key} className="prompt-name" data-row={key} data-coming="" title={one.problem ?? undefined}>{saidOf(one)}</p>;
  };
  return (
    <div ref={root} className="prompt-desk" style={{ width }} data-shelved={groups.some((one) => one.key !== null) || undefined}>
      <div className="prompt-names" onPointerMove={pointing.onPointerMove} onPointerLeave={pointing.onPointerLeave} onFocus={onFocus}>
        {groups.map(({ key, name, count, entries }) => (
          <section key={key ?? 'all'} aria-label={name || '文字提示词'}>
            {key !== null && (
              <h2 className="prompt-names-shelf" data-row={`shelf-${key}`} data-shelf={key}>
                {name}
                {(count > 0 || !entries.length) && <span>{count || EMPTY}</span>}
              </h2>
            )}
            {entries.map(rowOf)}
          </section>
        ))}
      </div>
      {reading?.prompt && (
        <TextPane {...acts} prompt={reading.prompt} fills={fillsIn(reading.prompt, view.fills.get(reading.prompt.id)) ?? NONE} terms={terms} width={width}
          at={text} said={reading.prompt.id === saidOne} onHome={narrowed(view) && !view.bin ? acts.onHome : null} onCopy={() => copy(reading.prompt!)}
          onFill={(raw, to) => fillIn(store, reading.prompt!, raw, to)} onUnfill={() => store.unfill(reading.prompt!.id)} onRead={onRead} />
      )}
      {reading?.bundle && (
        <BundlePane bundle={reading.bundle} spread={reading.spread !== undefined} width={width} at={text} said={saidOne} onCopy={copyOnly}
          onItem={acts.onItem} onMore={acts.onBundle} onTurn={calls.tap} onPick={pick} onRead={onRead} />
      )}
    </div>
  );
}
