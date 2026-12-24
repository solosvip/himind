// 挑一个的小面板（「移动到」「新建主题放在哪」用）：样子和勾几个的那个（CheckPicker）一样，上面搜索框、下面一行一个，名字后面淡淡写它在哪。
// ↑↓ 在几行里走（鼠标停上去也是），↩ 点亮着的那一行，Esc 关掉（面板自己管）。点了就交给 onPick，面板由外面关。
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import { SearchField } from './Field';
import { nameMatches } from './nameMatches';
import './checkPicker.css';

/** 一回最多摆这么多行：再多靠打字找 */
const MOST = 200;

export interface PickOneProps<T extends { id: string; name: string; note?: string }> {
  all: readonly T[];
  words: {
    /** 搜索框里的灰字 */
    search: string;
    /** 读屏念的这一列是什么 */
    list: string;
    none: string;
  };
  onPick(one: T): void;
}

export function PickOne<T extends { id: string; name: string; note?: string }>({ all, words, onPick }: PickOneProps<T>) {
  const [query, setQuery] = useState('');
  const [cur, setCur] = useState(0);
  const found = all.filter((one) => nameMatches(one.name, query) || nameMatches(one.note ?? '', query)).slice(0, MOST);
  const at = Math.min(cur, Math.max(0, found.length - 1));
  const list = useRef<HTMLDivElement>(null);
  // 用键盘走到看不见的那一行：跟着滚
  useEffect(() => void list.current?.querySelector('[data-hi]')?.scrollIntoView({ block: 'nearest' }), [at, query]);

  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'ArrowDown') setCur(Math.min(found.length - 1, at + 1));
    else if (event.key === 'ArrowUp') setCur(Math.max(0, at - 1));
    else if (event.key === 'Enter') found[at] && onPick(found[at]!);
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
      <div className="pick-list" role="listbox" aria-label={words.list} ref={list}>
        {found.map((one, index) => (
          <button
            key={one.id}
            type="button"
            tabIndex={-1}
            className="pick-row"
            role="option"
            aria-selected={index === at}
            data-hi={index === at || undefined}
            onPointerMove={() => index !== at && setCur(index)}
            onClick={() => onPick(one)}
          >
            <span className="pick-name">{one.name}</span>
            {one.note && <span className="pick-note">{one.note}</span>}
          </button>
        ))}
        {found.length === 0 && <p className="pick-none">{words.none}</p>}
      </div>
    </div>
  );
}
