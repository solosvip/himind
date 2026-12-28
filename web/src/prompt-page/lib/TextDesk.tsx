// 文字那一类（提示词第 04 张）：没有画面，让题目撑起来。左边一列题目，指着哪条，右边（TextPane）就读哪条；点题目就是复制它，全文上扫过一道。
// 正读着哪条记在 promptView 的 open 里：离开这一页再回来、收放侧栏、来了新的，读的还是它。
// 怎么滚、右边那一栏长到哪在 deskScroll，怎么算指着一条在 pointing。
import { memo, useEffect, useImperativeHandle, useLayoutEffect, useMemo, useRef, useState, type FocusEvent } from 'react';
import type { Prompt } from '../../bridge';
import { recallPlace, rememberPlace } from '../../long-list';
import { layerOpen, scrollParent } from '../../parts';
import type { Fills, Prompts, Shelf } from '../../prompts';
import { saidOf } from './Coming';
import { Copied, useCopied } from './Copied';
import { DeskScroll } from './deskScroll';
import { groupsOf, type KindWallProps } from './KindWall';
import { usePointing } from './pointing';
import { Hits } from './PromptWords';
import { toFirstHit, useBoxAt } from './SideParts';
import { sweep } from './sweep';
import { TextPane } from './TextPane';
import { EMPTY } from './wallPlan';
import './textDesk.css';

const NONE: Fills = {};
const rowOf = (id: number) => `p${id}`;
const rowAt = (root: HTMLElement, id: number) => root.querySelector<HTMLElement>(`[data-row="${rowOf(id)}"]`);

export function TextDesk({ prompts, shelves, coming, width, high, terms, asked, resizing, resume, place, acts, ref }: KindWallProps) {
  const { store, view } = prompts, groups = useMemo(() => groupsOf(shelves, coming), [shelves, coming]);
  const { order, at, reading } = useReading(prompts, shelves), text = useBoxAt(), root = useRef<HTMLDivElement>(null);
  const scroll = useRef<DeskScroll | null>(null), [said, say] = useCopied(), [copied, setCopied] = useState<{ id: number } | null>(null);
  /** 鼠标指着换的，那一行本来就在眼前；别的办法换的要让它露出来 */
  const pointed = useRef(false), back = useRef(resume), readPlace = `${place}/全文`;

  const read = (prompt: Prompt, byMouse: boolean) => {
    if (prompt.id === reading?.id) return;
    pointed.current = byMouse;
    store.set({ open: prompt.id });
  };
  const copy = (prompt: Prompt) => {
    pointing.cancel();
    acts.onCopy(prompt);
    say();
    setCopied({ id: prompt.id });
    read(prompt, true);
  };
  const step = (by: 1 | -1) => {
    const next = order[at + by];
    pointing.cancel();
    // 停在全文上按的：那个框要换掉，先把焦点交给左边这一列
    if (next && text.box.current?.contains(document.activeElement)) rowAt(root.current!, reading!.id)?.focus({ preventScroll: true });
    if (next) read(next, false);
    return reading !== null;
  };
  const latest = useRef({ read, copy, step, order, reading, store, view });
  latest.current = { read, copy, step, order, reading, store, view };
  const pointing = usePointing(() => layerOpen() || (scroll.current?.busy ?? false), (id) => {
    const one = order.find((each) => each.id === id);
    if (one) read(one, true);
  });
  const calls = useMemo(() => ({ copy: (prompt: Prompt) => latest.current.copy(prompt) }), []);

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
  useLayoutEffect(() => scroll.current?.lay(asked, resizing), [groups, asked, width, high]);

  // 换了一条：看不见的滚到看得见，全文从头读起；搜着的，头一处搜到的露出来
  useLayoutEffect(() => {
    const box = text.box.current, first = back.current, byMouse = pointed.current, going = view.aim;
    back.current = pointed.current = false;
    if (!reading || !box) return;
    scroll.current?.fit();
    // 离开这一页再回来：滚到哪照原来的，全文也接着上回读到的地方
    const left = first ? recallPlace(readPlace) : null;
    if (left && left !== 'top' && left.key === reading.id) box.scrollTop = left.offset;
    else toFirstHit(box);
    rememberPlace(readPlace, { key: reading.id, offset: box.scrollTop });
    const row = rowAt(root.current!, reading.id);
    if (row && root.current!.firstElementChild!.contains(document.activeElement)) row.focus({ preventScroll: true });
    // 去一组的，由去的那一下滚
    if (!byMouse && !(going ? 'shelf' in going : first)) scroll.current?.reveal(rowOf(reading.id));
  }, [reading?.id, asked]);
  useLayoutEffect(() => {
    if (copied && copied.id === reading?.id) sweep([text.run.current]);
  }, [copied]);

  useImperativeHandle(ref, () => ({
    toShelf: (key, jump) => scroll.current?.toShelf(key, jump),
    moved: () => scroll.current?.fit(),
    step: (by) => latest.current.step(by),
    move: (by) => latest.current.step(by),
    play: () => false,
    fold: async () => undefined,
    copy() {
      const { reading, copy } = latest.current;
      if (reading) copy(reading);
      return reading !== null;
    },
  }), []);

  const onFocus = (event: FocusEvent) => {
    const id = Number(event.target.closest<HTMLElement>('[data-prompt]')?.dataset.prompt), one = order.find((each) => each.id === id);
    if (one && event.target.matches(':focus-visible')) read(one, false);
  };
  const saidOne = said && copied ? copied.id : null;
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
            {entries.map(({ key: row, prompt, coming: one }) =>
              prompt ? (
                <Name key={row} {...{ row, prompt, terms }} on={prompt.id === reading?.id} said={prompt.id === saidOne} onCopy={calls.copy} />
              ) : (
                one && <p key={row} className="prompt-name" data-row={row} data-coming="" title={one.problem ?? undefined}>{saidOf(one)}</p>
              ))}
          </section>
        ))}
      </div>
      {reading && (
        <TextPane {...acts} prompt={reading} fills={view.fills.get(reading.id) ?? NONE} terms={terms} width={width} at={text} said={reading.id === saidOne}
          onCopy={() => copy(reading)} onFill={(raw, to) => store.fill(reading.id, raw, to)} onUnfill={() => store.unfill(reading.id)}
          onRead={(offset) => rememberPlace(readPlace, { key: reading.id, offset })} />
      )}
    </div>
  );
}

interface NameProps {
  row: string;
  prompt: Prompt;
  terms: readonly string[];
  /** 正读着它 */
  on: boolean;
  said: boolean;
  onCopy(prompt: Prompt): void;
}

/** 左边的一条题目。Tab 只停在正读着的那条上，在这一列里用 ↑ ↓ 换；鼠标点了不留焦点，不然空格就按到它了 */
const Name = memo(function Name({ row, prompt, terms, on, said, onCopy }: NameProps) {
  return (
    <button type="button" className="prompt-name" data-row={row} data-prompt={prompt.id} data-on={on || undefined} data-said={said || undefined}
      aria-current={on || undefined} tabIndex={on ? 0 : -1} onMouseDown={(event) => event.preventDefault()} onClick={() => onCopy(prompt)}>
      <span>
        <Hits text={prompt.title} terms={terms} />
        {on && (
          <span className="prompt-name-copy">
            <Copied said={said} />
          </span>
        )}
      </span>
    </button>
  );
});

/** 正读着哪条：正要去的（点了侧栏的一组、提示条上的「查看」）先算；没定过的、换了搜的以后读头一条；原来那条没有了的，读顶上来的那条 */
function useReading({ store, view: { open, aim } }: Prompts, shelves: readonly Shelf[]) {
  const order = useMemo(() => shelves.flatMap((one) => one.prompts), [shelves]), was = useRef(0);
  const inShelf = (key: Shelf['key']) => (key === null ? undefined : shelves.find((one) => one.key === key)?.prompts[0]?.id);
  const want = (aim && ('prompt' in aim ? aim.prompt : inShelf(aim.shelf))) ?? open, found = order.findIndex((one) => one.id === want);
  const at = found >= 0 ? found : want === null ? 0 : Math.min(was.current, order.length - 1), reading = order[at] ?? null;
  useEffect(() => {
    was.current = at;
    if (reading && reading.id !== open) store.set({ open: reading.id });
  });
  return { order, at, reading };
}
