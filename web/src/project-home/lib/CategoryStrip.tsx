// 首页的分类条（GitHub这条线第 11 张，照搬 HiGitHub 的 categories、strip）：一排分类，带图标和数量，数量跟着现在的条件变；
// 点一下只看这一类（去它那一页），再点一次回到全部；它有子分类时第二行列出来。鼠标停上去一小会儿，墙上别的类先压暗。
// 一行放不下时两头淡出、各有一个小箭头，选中的那个滚进看得见的地方。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import type { Category } from '../../bridge';
import { branches, categoryIcon, categoryPath } from '../../categories';
import { Icon, type IconName } from '../../icons';
import { reducedMotion } from '../../parts';
import { projectColor } from '../../projects';
import './categoryStrip.css';

export type Kind = number | 'none' | null;

export interface CategoryStripProps {
  categories: readonly Category[];
  counts: ReadonlyMap<number | 'none', number>;
  all: number;
  /** 收过东西的才列 */
  used: ReadonlySet<number | 'none'>;
  selected: Kind;
  onSelect(kind: Kind): void;
  onPeek(kind: Kind): void;
}

const PEEK_MS = 110;
/** 离两头这么近的算被淡出盖着、看不清 */
const FADE = 64;

export function CategoryStrip({ categories, counts, all, used, selected, onSelect, onPeek }: CategoryStripProps) {
  const tops = useMemo(() => branches(categories), [categories]);
  const top = typeof selected === 'number' ? (categories.find((one) => one.id === selected)?.parent ?? selected) : selected;
  const children = tops.find((one) => one.category.id === top)?.children.filter((one) => used.has(one.id) || one.id === selected) ?? [];
  const listed = tops.filter(({ category }) => used.has(category.id) || category.id === top);
  const chip = (one: Category) => ({ icon: categoryIcon(one), name: one.name, tone: projectColor({ ...one, path: categoryPath(one, categories) }) });
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(timer.current), []);
  const peek = (kind: Kind) => {
    clearTimeout(timer.current);
    if (kind === null) onPeek(null);
    else timer.current = setTimeout(() => onPeek(kind), PEEK_MS);
  };
  return (
    <div className="home-cats" role="group" aria-label="分类">
      <Strip focus={String(top)} count={listed.length}>
        <Chip icon="grid" name="全部" n={all} on={selected === null} onClick={() => onSelect(null)} />
        {listed.map(({ category }) => {
          const n = counts.get(category.id) ?? 0;
          return (
            <Chip
              key={category.id}
              {...chip(category)}
              n={n}
              on={category.id === top}
              onClick={() => onSelect(category.id === selected ? null : category.id)}
              onHover={(on) => peek(on && n > 0 ? category.id : null)}
            />
          );
        })}
        {(used.has('none') || selected === 'none') && (
          <Chip icon="tag" name="尚未归类" n={counts.get('none') ?? 0} on={selected === 'none'}
            onClick={() => onSelect(selected === 'none' ? null : 'none')} onHover={(on) => peek(on ? 'none' : null)} />
        )}
      </Strip>
      {children.length > 0 && (
        <Strip focus={String(selected)} count={children.length}>
          {children.map((one) => (
            <Chip key={one.id} {...chip(one)} n={counts.get(one.id) ?? 0} on={one.id === selected}
              onClick={() => onSelect(one.id === selected ? one.parent : one.id)} />
          ))}
        </Strip>
      )}
    </div>
  );
}

interface ChipProps {
  icon: IconName;
  name: string;
  n: number;
  on: boolean;
  tone?: string;
  onClick(): void;
  onHover?(on: boolean): void;
}

function Chip({ icon, name, n, on, tone, onClick, onHover }: ChipProps) {
  return (
    <button
      type="button"
      className="home-cat part-focus"
      aria-pressed={on}
      data-empty={n === 0 || undefined}
      style={tone ? ({ '--tone': tone } as CSSProperties) : undefined}
      onClick={onClick}
      onPointerEnter={() => onHover?.(true)}
      onPointerLeave={() => onHover?.(false)}
    >
      <Icon name={icon} size="md" />
      <span>{name}</span>
      <span className="home-cat-n">{n}</span>
    </button>
  );
}

/** 横着滑的一行；focus 换了把按下的那个滚进眼里 */
function Strip({ focus, count, children }: { focus: string; count: number; children: React.ReactNode }) {
  const area = useRef<HTMLDivElement>(null);
  const [more, setMore] = useState({ left: false, right: false });
  useLayoutEffect(() => {
    const sc = area.current;
    if (!sc) return;
    const look = () => {
      const next = { left: sc.scrollLeft > 2, right: sc.scrollLeft + sc.clientWidth < sc.scrollWidth - 2 };
      setMore((was) => (was.left === next.left && was.right === next.right ? was : next));
    };
    look();
    const resized = new ResizeObserver(look);
    resized.observe(sc);
    for (const one of sc.children) resized.observe(one);
    sc.addEventListener('scroll', look, { passive: true });
    return () => {
      resized.disconnect();
      sc.removeEventListener('scroll', look);
    };
  }, [count]);
  const roll = (left: number) => area.current?.scrollTo({ left, behavior: reducedMotion() ? 'auto' : 'smooth' });
  const first = useRef(true);
  useEffect(() => {
    const sc = area.current, on = sc?.querySelector<HTMLElement>('[aria-pressed="true"]');
    const jump = first.current;
    first.current = false;
    if (!sc || !on) return;
    const { offsetLeft: left, offsetWidth: width } = on;
    if (left >= sc.scrollLeft + FADE && left + width <= sc.scrollLeft + sc.clientWidth - FADE) return;
    const to = left - (sc.clientWidth - width) / 2;
    if (jump) sc.scrollLeft = to;
    else roll(to);
  }, [focus, count]);
  const page = (dir: 1 | -1) => area.current && roll(area.current.scrollLeft + dir * Math.round(area.current.clientWidth * 0.6));
  return (
    <div className="home-strip" data-left={more.left || undefined} data-right={more.right || undefined}>
      <div ref={area} className="home-strip-area">
        {children}
      </div>
      {more.left && <Arrow dir="left" onClick={() => page(-1)} />}
      {more.right && <Arrow dir="right" onClick={() => page(1)} />}
    </div>
  );
}

/** 键盘用 Tab 走得到每个分类，箭头只给鼠标 */
const Arrow = ({ dir, onClick }: { dir: 'left' | 'right'; onClick(): void }) => (
  <button type="button" className="home-strip-more" data-dir={dir} tabIndex={-1} aria-hidden="true" onClick={onClick}>
    <Icon name={dir === 'left' ? 'back' : 'chevronR'} size="sm" />
  </button>
);
