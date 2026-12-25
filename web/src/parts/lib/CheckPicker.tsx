// 勾几个的小面板（放进分类、为什么收都用它）：上面搜索框（一打开就能打字筛，也能直接新建；焦点由面板放进来），下面一行一个：勾选框、图标、名字、几条。
// 勾一下立刻生效，可以勾几个；对着几条时，只有一部分勾着的那一个画一道横线，点一下全勾上。打的字没有这个名字的时，最后一行「新建…「…」」。
// ↑↓ 在几行里走（鼠标停上去也是），↩ 点亮着的那一行，Esc 关掉（面板自己管）。
// 面板开着时这几条勾着哪些由这里记着（勾了马上变，不等列表那边换上）；没成的改回去，说为什么由给进来的 onToggle 管。
// 名字旁边画什么（图标、缩不缩、写不写上一层、几条）各家不一样，由 look 给。
import { useState, type KeyboardEvent } from 'react';
import { Icon, type IconName } from '../../icons';
import { SearchField } from './Field';
import { nameMatches } from './nameMatches';
import './checkPicker.css';

export interface CheckPickerProps<T extends { id: number; name: string }> {
  all: readonly T[];
  /** 对着哪几条，现在各勾着哪些 */
  targets: readonly { id: number; chosen: readonly number[] }[];
  words: {
    /** 搜索框里的灰字 */
    search: string;
    /** 读屏念的这一列是什么 */
    list: string;
    create(name: string): string;
    none: string;
    foot: string;
  };
  look?: {
    icon?(one: T): IconName;
    /** 打着字筛的时候写的（连着上一层写） */
    path?(one: T, all: readonly T[]): string;
    /** 往里缩一格；打着字筛的时候上一层不一定也在，不缩 */
    sub?(one: T): boolean;
    /** 几条：start 是打开时这几条勾着的，now 是现在的 */
    count?(one: T, all: readonly T[], start: readonly (readonly number[])[], now: readonly (readonly number[])[]): number;
    /** 新建的会和这一个撞名（不给就是名字一样就撞）：分类新建在最上层，只和最上层的比，子分类同名的照样能建 */
    clashes?(one: T): boolean;
  };
  /** 这几条都勾上（add）、都去掉；没成回 false */
  onToggle(one: T, add: boolean): Promise<boolean>;
  /** 新建这个名字的并给这几条勾上；没建成回 null。不给就是只能挑现成的 */
  onCreate?(name: string): Promise<T | null>;
}

type Check = 'on' | 'mixed' | 'off';

export function CheckPicker<T extends { id: number; name: string }>({ all: given, targets, words, look = {}, onToggle, onCreate }: CheckPickerProps<T>) {
  const [query, setQuery] = useState('');
  const [cur, setCur] = useState(0);
  const [all, setAll] = useState(given);
  const start = useState(() => targets.map((target) => target.chosen))[0];
  // 这几条现在各勾着哪些（勾了马上变）
  const [chosen, setChosen] = useState(start);
  const shown = all.filter((one) => nameMatches(one.name, query));
  const name = query.trim();
  const offerNew = onCreate !== undefined && name !== '' && !all.some((one) => one.name === name && (look.clashes?.(one) ?? true));
  const rows = shown.length + (offerNew ? 1 : 0);
  const at = Math.min(cur, Math.max(0, rows - 1));

  const check = (id: number): Check => {
    const n = chosen.filter((ids) => ids.includes(id)).length;
    return n === 0 ? 'off' : n >= targets.length ? 'on' : 'mixed';
  };

  async function toggle(one: T) {
    const before = chosen;
    const add = check(one.id) !== 'on';
    const put = (ids: readonly number[]) => [...ids.filter((id) => id !== one.id), ...(add ? [one.id] : [])];
    setChosen((was) => was.map(put));
    if (await onToggle(one, add)) return;
    // 没成：这一个摆回原来的样子（别的几个可能又点过了，不动）
    setChosen((was) => was.map((ids, n) => [...ids.filter((id) => id !== one.id), ...(before[n]!.includes(one.id) ? [one.id] : [])]));
  }

  async function create() {
    setQuery('');
    setCur(0);
    const made = await onCreate?.(name);
    if (!made) return;
    setAll((was) => [...was, made]);
    setChosen((was) => was.map((ids) => [...ids, made.id]));
  }

  const run = (index: number) => {
    const one = shown[index];
    if (one) void toggle(one);
    else if (offerNew && index === shown.length) void create();
  };

  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'ArrowDown') setCur(Math.min(rows - 1, at + 1));
    else if (event.key === 'ArrowUp') setCur(Math.max(0, at - 1));
    else if (event.key === 'Enter') run(at);
    else return;
    event.preventDefault();
  };

  return (
    <div className="pick">
      <SearchField
        className="pick-field"
        value={query}
        onChange={(value) => {
          setQuery(value);
          setCur(0);
        }}
        onKeyDown={key}
        label={words.search}
        placeholder={words.search}
        surface="glass"
      />
      <div className="pick-list" role="listbox" aria-label={words.list} aria-multiselectable="true">
        {shown.map((one, index) => {
          const state = check(one.id);
          const n = look.count?.(one, all, start, chosen) ?? 0;
          return (
            <button
              key={one.id}
              type="button"
              tabIndex={-1}
              className="pick-row"
              data-sub={look.sub?.(one) && !name ? '' : undefined}
              role="option"
              aria-selected={state === 'on'}
              data-state={state}
              data-hi={index === at || undefined}
              onPointerMove={() => index !== at && setCur(index)}
              onClick={() => run(index)}
            >
              <span className="pick-check" data-state={state}>
                {state === 'on' ? <Icon name="check" size="sm" /> : state === 'mixed' ? <i /> : null}
              </span>
              {look.icon && <Icon name={look.icon(one)} size="md" />}
              <span className="pick-name">{(name && look.path?.(one, all)) || one.name}</span>
              {n > 0 && <span className="pick-n">{n}</span>}
            </button>
          );
        })}
        {offerNew && (
          <button
            type="button"
            tabIndex={-1}
            className="pick-row"
            data-new=""
            data-hi={at === shown.length || undefined}
            onPointerMove={() => at !== shown.length && setCur(shown.length)}
            onClick={() => run(shown.length)}
          >
            <span className="pick-check" data-state="new">
              <Icon name="plus" size="sm" />
            </span>
            <span className="pick-name">{words.create(name)}</span>
          </button>
        )}
        {rows === 0 && <p className="pick-none">{words.none}</p>}
      </div>
      <p className="pick-foot">{targets.length > 1 ? `对选中的 ${targets.length} 条生效` : words.foot}</p>
    </div>
  );
}
