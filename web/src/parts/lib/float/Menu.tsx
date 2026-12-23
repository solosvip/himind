// 菜单（DESIGN.md「零件」，docs/adr/0003）：自己画的，浅色玻璃浮层、灰色高亮，项 26 高；左边图标，右边快捷键；
// 有下一级的项右边写现在选的是什么（小胶囊），再跟一个小箭头；几样短的直接在一行里挑（MenuChoices）。右键菜单、「更多」、下拉选择都是它。
// 键盘：↑↓ 走（跳过分隔线、小标题、灰掉的），Home、End 到头尾，↩ 或空格执行，→ 打开下一级、← 收回（停在直接挑的那种行上时 ←→ 换着挑），Esc 一层层关，打字母跳到这几个字开头的项。
// 鼠标：停 0.2 秒打开下一级；往开着的下一级斜着走、路过别的项时，0.3 秒之内不换（不然下一级刚开就被换掉）。
import { useEffect, useId, useRef, useState, type PointerEvent as ReactPointerEvent } from 'react';
import { fadeAway } from './fadeAway';
import { closeFloat, type OpenMenu } from './floatStore';
import { first, isItem, jump, last, step, type MenuEntry } from './menuModel';
import { MenuLevel } from './MenuLevel';
import './menu.css';
import { isComposing } from '../composing';

const SUB_OPEN_MS = 200;
const GRACE_MS = 300;
const TYPE_GAP_MS = 800;

type Level = { entries: readonly MenuEntry[]; cur: number; /** 上一级里打开它的那一项（根这一层是 -1） */ from: number };
type Point = [number, number];
/** 往下一级斜着走的那块三角：出发点 → 下一级靠这边的上下两角；until 之前在三角里路过别的项不算数 */
type Grace = { level: number; until: number; corner: Point; top: Point; bottom: Point; timer: number };


export function MenuView({ menu, leaving }: { menu: OpenMenu; leaving: boolean }) {
  const [levels, setLevels] = useState<Level[]>(() => [{ entries: menu.entries, cur: menu.initial ?? -1, from: -1 }]);
  const [active, setActive] = useState(0);
  const prefix = useId();
  const boxes = useRef<(HTMLDivElement | null)[]>([]);
  const subTimer = useRef(0);
  const grace = useRef<Grace | null>(null);
  const typed = useRef({ text: '', at: 0 });
  // 计时器到点时要看最新的样子，不看定计时器那一刻的
  const latest = useRef({ levels, active });
  latest.current = { levels, active };

  const highlight = (level: number, cur: number) => setLevels((all) => all.map((l, i) => (i === level ? { ...l, cur } : l)));
  // 收起 level 往下的几层（收起的那几层淡出）
  const closeSub = (level: number) => {
    for (const box of boxes.current.slice(level + 1)) if (box) fadeAway(box);
    setLevels((all) => all.slice(0, level + 1));
    setActive((a) => Math.min(a, level));
  };
  const openSub = (level: number, index: number, byKey: boolean) => {
    window.clearTimeout(subTimer.current);
    const entry = latest.current.levels[level]?.entries[index];
    if (!entry || !isItem(entry) || !entry.submenu || entry.disabled) return;
    const submenu = entry.submenu;
    // 开着的是别的项的下一级：先让它淡出
    const shown = latest.current.levels[level + 1];
    if (shown && shown.from !== index) for (const box of boxes.current.slice(level + 1)) if (box) fadeAway(box);
    setLevels((all) => {
      if (all[level + 1]?.from === index) return all.map((l, i) => (i === level + 1 && byKey ? { ...l, cur: first(l.entries) } : l));
      return [...all.slice(0, level + 1), { entries: submenu, cur: byKey ? first(submenu) : -1, from: index }];
    });
    if (byKey) setActive(level + 1);
  };
  const run = (level: number, index: number, byKey: boolean) => {
    const entry = latest.current.levels[level]?.entries[index];
    if (!entry || !isItem(entry) || entry.disabled) return;
    if (entry.submenu) return openSub(level, index, byKey);
    closeFloat();
    entry.onSelect?.();
  };

  // 鼠标停在一项上：高亮它，有下一级的停一会儿再打开；灰掉的不亮（别的也不亮）
  const pick = (level: number, index: number) => {
    const { levels: all, active: at } = latest.current;
    if (at !== level) setActive(level);
    const here = all[level];
    const entry = here?.entries[index];
    const usable = !!entry && isItem(entry) && !entry.disabled;
    const to = usable ? index : -1;
    if (!here || here.cur === to) return;
    highlight(level, to);
    window.clearTimeout(subTimer.current);
    if (all[level + 1] && all[level + 1]!.from !== index) closeSub(level);
    if (usable && entry.submenu) subTimer.current = window.setTimeout(() => openSub(level, index, false), SUB_OPEN_MS);
  };
  // 正往开着的下一级斜着走（在三角里）时先不换；到点了鼠标还停在这一项上才换
  const hover = (level: number, index: number, event: ReactPointerEvent<HTMLElement>) => {
    const g = grace.current;
    if (g && g.level === level && performance.now() < g.until && inTriangle([event.clientX, event.clientY], g)) {
      const item = event.currentTarget;
      window.clearTimeout(g.timer);
      g.timer = window.setTimeout(() => item.matches(':hover') && pick(level, index), g.until - performance.now());
      return;
    }
    if (g) window.clearTimeout(g.timer);
    grace.current = null;
    pick(level, index);
  };
  const aim = (level: number, index: number, event: ReactPointerEvent<HTMLElement>) => {
    const sub = boxes.current[level + 1], own = boxes.current[level];
    if (!sub || !own || latest.current.levels[level + 1]?.from !== index) return;
    const r = sub.getBoundingClientRect();
    const flipped = r.left < own.getBoundingClientRect().left;
    const x = flipped ? r.right : r.left;
    grace.current = { level, until: performance.now() + GRACE_MS, corner: [event.clientX + (flipped ? 4 : -4), event.clientY], top: [x, r.top], bottom: [x, r.bottom], timer: 0 };
  };
  // 鼠标离开这一块就不高亮了；下一级开着时留着，那是回来的路
  const leave = (level: number) => {
    window.clearTimeout(subTimer.current);
    if (!latest.current.levels[level + 1]) highlight(level, -1);
  };

  // 菜单开着时键盘都归它，别的快捷键不算
  useEffect(() => {
    if (leaving) return;
    const key = (event: KeyboardEvent) => {
      const { levels: all, active: level } = latest.current;
      const here = all[level];
      if (!here || isComposing(event)) return;
      const k = event.key;
      if (k === 'ArrowDown' || k === 'ArrowUp') {
        const to = step(here.entries, here.cur, k === 'ArrowDown' ? 1 : -1);
        highlight(level, to);
        if (all[level + 1] && all[level + 1]!.from !== to) closeSub(level);
      } else if (k === 'Home' || k === 'End') highlight(level, k === 'Home' ? first(here.entries) : last(here.entries));
      else if ((k === 'ArrowLeft' || k === 'ArrowRight') && here.entries[here.cur]?.kind === 'choices') choose(boxes.current[level], here.cur, k === 'ArrowRight' ? 1 : -1);
      else if (k === 'ArrowRight') openSub(level, here.cur, true);
      else if (k === 'Escape' && all[level + 1]) closeSub(level); // 鼠标停出来的下一级还开着：先收它
      else if ((k === 'ArrowLeft' || k === 'Escape') && level > 0) {
        closeSub(level - 1);
        setActive(level - 1);
      } else if (k === 'Escape') closeFloat();
      else if (k === 'Enter' || k === ' ') run(level, here.cur, true);
      else if (k === 'Tab') closeFloat();
      else if (k.length === 1 && !event.metaKey && !event.ctrlKey && !event.altKey) {
        const t = performance.now();
        typed.current = { text: (t - typed.current.at < TYPE_GAP_MS ? typed.current.text : '') + k, at: t };
        highlight(level, jump(here.entries, here.cur, typed.current.text));
      } else return;
      event.preventDefault();
      event.stopPropagation();
    };
    document.addEventListener('keydown', key, true);
    return () => document.removeEventListener('keydown', key, true);
  }, [leaving]);

  // 点外面、窗口大小变了、窗口失去焦点、外面滚动了，都关
  useEffect(() => {
    if (leaving) return;
    const inside = (target: EventTarget | null) => target instanceof Node && boxes.current.some((box) => box?.contains(target));
    const down = (event: PointerEvent) => {
      if (inside(event.target)) return;
      // 点打开它的按钮：按钮的点击自己会收起（openMenu 认得同一颗按钮）
      if (menu.at instanceof HTMLElement && event.target instanceof Node && menu.at.contains(event.target)) return;
      closeFloat();
    };
    const shut = () => closeFloat({ instant: true });
    const scroll = (event: Event) => inside(event.target) || closeFloat();
    document.addEventListener('pointerdown', down, true);
    document.addEventListener('scroll', scroll, true);
    window.addEventListener('resize', shut);
    window.addEventListener('blur', shut);
    return () => {
      document.removeEventListener('pointerdown', down, true);
      document.removeEventListener('scroll', scroll, true);
      window.removeEventListener('resize', shut);
      window.removeEventListener('blur', shut);
    };
  }, [leaving, menu.at]);

  // 打开它的按钮写明「开着一个菜单」；右键点的那一条画框；关的时候焦点还在菜单里的，还回去
  useEffect(() => {
    const anchor = menu.at instanceof HTMLElement ? menu.at : null;
    if (leaving) {
      const focusInside = boxes.current.some((box) => box?.contains(document.activeElement));
      if ((focusInside || document.activeElement === document.body) && menu.returnFocus?.isConnected) menu.returnFocus.focus({ preventScroll: true });
      return;
    }
    anchor?.setAttribute('aria-haspopup', 'menu');
    anchor?.setAttribute('aria-expanded', 'true');
    menu.target?.setAttribute('data-context', '');
    return () => {
      anchor?.setAttribute('aria-expanded', 'false');
      menu.target?.removeAttribute('data-context');
    };
  }, [leaving, menu]);

  // 焦点放在正在用键盘的那一层上
  useEffect(() => {
    if (!leaving) boxes.current[active]?.focus({ preventScroll: true });
  }, [active, leaving, levels.length]);

  useEffect(
    () => () => {
      window.clearTimeout(subTimer.current);
      if (grace.current) window.clearTimeout(grace.current.timer);
    },
    [],
  );

  return (
    <>
      {levels.map((here, level) => (
        <MenuLevel
          key={`${level}:${here.from}`}
          menu={menu}
          level={level}
          entries={here.entries}
          cur={here.cur}
          openFrom={levels[level + 1]?.from ?? -1}
          from={here.from}
          idPrefix={`${prefix}${level}-`}
          leaving={leaving}
          boxes={boxes}
          onHover={hover}
          onAim={aim}
          onLeave={leave}
          onRun={run}
        />
      ))}
    </>
  );
}

/** 键盘停在直接挑的那一行上：换成左边、右边那样，到头停住 */
function choose(box: HTMLElement | null | undefined, index: number, by: 1 | -1) {
  const options = [...(box?.querySelectorAll<HTMLElement>(`[data-index="${index}"] .menu-choice`) ?? [])];
  options[options.findIndex((one) => one.ariaChecked === 'true') + by]?.click();
}

/** 点 p 在不在 grace 记下的三角里 */
function inTriangle(p: Point, g: Grace) {
  const side = (a: Point, b: Point) => (p[0] - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (p[1] - b[1]);
  const s = [side(g.corner, g.top), side(g.top, g.bottom), side(g.bottom, g.corner)];
  return !(s.some((v) => v < 0) && s.some((v) => v > 0));
}
