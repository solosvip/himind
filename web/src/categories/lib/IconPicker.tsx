// 换一个分类的图标（待定第 32 张）：分类右键或「⋯」菜单里的「更换图标」打开的小面板。
// 上面搜索框（焦点由面板放进来）；没打字时先一组「推荐」（照名字配得上的几个，没有就不列），再照名单分组排全部；打了字只列搜到的。
// 点一个立即换上、面板收起；现在用的那个有选中的样子。自己挑过的，最下面多一颗「恢复自动选择」。
// ↑↓←→ 在格子里走（←→ 只在走进格子以后管，不抢输入框里挪光标），↩ 换上亮着的，Esc 关掉（面板自己管）。
// 格子那一块上下还有没露出来的，那一边淡出一截（滚动条藏着，2026-12-05 用户没看出下面还有，问「图标只有这么点？」）。
import { useLayoutEffect, useRef, useState, type KeyboardEvent } from 'react';
import type { Category } from '../../bridge';
import { Icon, type IconName } from '../../icons';
import { Button, SearchField } from '../../parts';
import { categoryIcon, CATEGORY_ICONS, findIcons, iconsFor, pickedIcon, type CategoryIcon } from './categoryIcons';
import './iconPicker.css';

/** 「推荐」最多一行 */
const RECOMMENDED = 8;

export interface IconPickerProps {
  category: Category;
  /** 换上这个（名单里的名字）；null 是改回自动配 */
  onPick(icon: string | null): void;
}

export function IconPicker({ category, onPick }: IconPickerProps) {
  const [query, setQuery] = useState('');
  const [at, setAt] = useState(-1);
  const box = useRef<HTMLDivElement>(null);
  const list = useRef<HTMLDivElement>(null);
  const [more, setMore] = useState<More>();
  const picked = pickedIcon(category);
  const now = categoryIcon(category);
  const groups = query.trim() ? [{ title: '', icons: findIcons(query) }] : groupsOf(category.name);
  const flat = groups.flatMap((group) => group.icons);
  const measure = () => {
    if (list.current) setMore(moreOf(list.current));
  };
  useLayoutEffect(measure, [query]);

  const cells = () => [...(box.current?.querySelectorAll<HTMLElement>('.icon-cell') ?? [])];
  const go = (next: number) => {
    setAt(next);
    cells()[next]?.scrollIntoView({ block: 'nearest' });
  };
  /** 上一行、下一行里离得最近的那一格（各组最后一行可能不满，照实际位置找） */
  const beside = (down: boolean) => {
    const rects = cells().map((cell) => cell.getBoundingClientRect());
    const from = rects[at];
    if (!from) return down && rects.length > 0 ? 0 : -1;
    const rows = rects.map((rect, index) => ({ rect, index })).filter(({ rect }) => (down ? rect.top > from.top : rect.top < from.top));
    if (rows.length === 0) return down ? at : -1;
    const top = rows.reduce((best, { rect }) => (down ? Math.min(best, rect.top) : Math.max(best, rect.top)), down ? Infinity : -Infinity);
    const gap = (one: { rect: DOMRect }) => Math.abs(one.rect.left - from.left);
    return rows.filter(({ rect }) => rect.top === top).reduce((best, one) => (gap(one) < gap(best) ? one : best)).index;
  };
  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'ArrowDown') go(beside(true));
    else if (event.key === 'ArrowUp') go(beside(false));
    else if (event.key === 'ArrowRight' && at >= 0) go(Math.min(flat.length - 1, at + 1));
    else if (event.key === 'ArrowLeft' && at >= 0) go(at - 1);
    else if (event.key === 'Enter' && flat[at]) onPick(flat[at].name);
    else return;
    event.preventDefault();
  };

  let index = -1;
  const cell = (one: CategoryIcon, group: string) => {
    index += 1;
    const here = index;
    return (
      <button
        key={group + one.name}
        type="button"
        tabIndex={-1}
        className="icon-cell"
        aria-label={one.label}
        aria-pressed={isNow(one.icon, now)}
        data-tip={one.label}
        data-hi={here === at || undefined}
        onClick={() => onPick(one.name)}
      >
        <Icon name={one.icon} size="lg" />
      </button>
    );
  };

  return (
    <div className="icon-pick" ref={box}>
      <SearchField
        className="pick-field"
        value={query}
        onChange={(value) => {
          setQuery(value);
          setAt(value.trim() ? 0 : -1);
        }}
        onKeyDown={key}
        label="搜索图标"
        placeholder="搜索图标"
        surface="glass"
      />
      <div className="icon-pick-list" ref={list} data-more={more} onScroll={measure}>
        {groups.map((group) => (
          <section key={group.title} aria-label={group.title || '搜索结果'}>
            {group.title && <div className="icon-pick-h">{group.title}</div>}
            <div className="icon-grid">{group.icons.map((one) => cell(one, group.title))}</div>
          </section>
        ))}
        {flat.length === 0 && <p className="pick-none">没有匹配的图标</p>}
      </div>
      <div className="icon-pick-foot">
        <span>{picked ? '已自选图标' : '根据分类名称自动选择'}</span>
        {picked && (
          <Button size="sm" onClick={() => onPick(null)}>
            恢复自动选择
          </Button>
        )}
      </div>
    </div>
  );
}

const isNow = (icon: IconName, now: IconName) => icon === now;

type More = 'above' | 'below' | 'both' | undefined;

/** 上面、下面还有没有没露出来的（差不到一点算到头了） */
function moreOf(list: HTMLElement): More {
  const above = list.scrollTop > 1;
  const below = list.scrollTop + list.clientHeight < list.scrollHeight - 1;
  return above && below ? 'both' : above ? 'above' : below ? 'below' : undefined;
}

/** 没打字时：推荐（照名字配得上的），再照名单的顺序一组组排全部 */
function groupsOf(name: string): { title: string; icons: CategoryIcon[] }[] {
  const recommended = iconsFor(name).slice(0, RECOMMENDED);
  const titles = [...new Set(CATEGORY_ICONS.map((one) => one.group))];
  const all = titles.map((title) => ({ title, icons: CATEGORY_ICONS.filter((one) => one.group === title) }));
  return recommended.length ? [{ title: '推荐', icons: recommended }, ...all] : all;
}
