// 搜索面板（第 18 张工单，DESIGN.md「交互」搜索，新原型 搜索面板.js）：只是一个写搜索条件的框，弹在窗口上方正中（和 ⌘K 一个框，parts 的 Palette）；
// 回车以后面板关掉，结果显示在主列表里（nav 的搜索结果页，记一步，「‹」退回来）。面板里不出搜索结果。
// 条件是框里的胶囊（来源、分类、作者、收藏时间），点 × 或光标在最前面按删除键去掉；框下面一排「＋分类 ＋作者 ＋收藏时间」，
// 点了在下面列出能挑的，打字能筛，↑↓ 挑、回车选，Esc 不挑了；直接打字时也提示对得上的（@ 开头只给作者，# 开头只给分类）。
// 没字也没有条件时回车不动（没什么可搜的）。用中文输入法打字时，选字的回车、删除键归输入法。
// 打开了语义搜索时（搜索第 05 张，data.semantic）框下面再一排：搜「文字 / 图片 / 视频 / 全部」、「含评论」（MeaningRow.tsx：图片、视频后面写能搜的几条，是 0 的灰着，第 07 张）；
// 回车时写进条件（what、comments），结果页照意思排。没打开时不出这一排，和关键词搜索一样。
// 挑哪些、挑了怎样都在 panel.ts（纯函数）。
import { useLayoutEffect, useRef, useState, type KeyboardEvent, type ReactNode } from 'react';
import type { Shell } from '../../bridge';
import { categoryIcon } from '../../categories';
import { Icon, type IconName } from '../../icons';
import { navGo, searchPage } from '../../nav';
import {
  AddTag,
  Avatar,
  BigInput,
  isComposing,
  Keycap,
  Marked,
  Palette,
  PaletteEmpty,
  PaletteFoot,
  PaletteList,
  PaletteRow,
  PaletteTop,
  Tag,
} from '../../parts';
import { sourceById } from '../../sources';
import {
  addable,
  choose,
  dropLast,
  KIND_NAME,
  placeholder,
  prefixKind,
  remove,
  resultSource,
  suggest,
  suggestionName,
  type Kind,
  type PanelData,
  type PanelNames,
  type PanelQuery,
  type Suggestion,
} from './panel';
import { MeaningRow } from './MeaningRow';
import { closeSearch, useSearchPanel } from './panelStore';
import { hasCondition, writeQuery } from './query';
import './search.css';

export interface SearchPanelProps {
  /** 数「图片」「视频」后面能搜的几条（搜索第 07 张） */
  shell: Shell;
  data: PanelData;
  names: PanelNames;
  /** 只收过一个来源时搜全部（没有来源胶囊）去哪个来源的结果页：现在只收 X，就是它（收过几个是全部来源一起搜，panel 的 resultSource） */
  fallbackSource: string;
}

export function SearchPanel({ shell, data, names, fallbackSource }: SearchPanelProps) {
  const { open, query: opened, turn } = useSearchPanel();
  return (
    <Palette open={open} onClose={closeSearch} label="搜索" className="search-panel">
      {opened && <Panel key={turn} start={opened} shell={shell} data={data} names={names} fallbackSource={fallbackSource} />}
    </Palette>
  );
}

function Panel({ start, shell, data, names, fallbackSource }: SearchPanelProps & { start: PanelQuery }) {
  const [query, setQuery] = useState(start);
  const [text, setText] = useState(start.q);
  // 正在从下面挑哪一种条件；挑之前框里打的字先收着，挑完放回去
  const [picking, setPicking] = useState<Kind | null>(null);
  const saved = useRef('');
  const input = useRef<HTMLInputElement>(null);
  const list = suggest(text, picking, query, data);
  const only = picking ?? prefixKind(text);
  // ↑↓ 挑着第几个：字、条件、挑的种类一变就回到默认——挑某一种时先挑着第一个，直接打字时不挑（回车是搜）
  const now = JSON.stringify([text, picking, query]);
  const [chosen, setChosen] = useState<{ at: string; n: number } | null>(null);
  const hi = chosen?.at === now ? chosen.n : only && list.length ? 0 : -1;
  const setHi = (n: number) => setChosen({ at: now, n });

  useLayoutEffect(() => {
    input.current?.focus();
    input.current?.select();
  }, []);

  const update = (next: { text?: string; query?: PanelQuery; picking?: Kind | null }) => {
    if (next.text !== undefined) setText(next.text);
    if (next.query) setQuery(next.query);
    if (next.picking !== undefined) setPicking(next.picking);
    input.current?.focus();
  };
  const startPick = (kind: Kind) => {
    if (!picking) saved.current = text;
    update({ picking: kind, text: '' });
  };
  const endPick = () => update({ picking: null, text: saved.current });
  const pick = (one: Suggestion) => {
    const next = choose(query, one);
    // 打字找到的：那几个字已经变成胶囊了
    update(picking ? { query: next, picking: null, text: saved.current } : { query: next, text: '' });
  };
  // 按意思搜时搜什么：从关键词搜索的结果页、别的页打开时先是「文字」
  const what = query.what ?? '文字';
  const submit = () => {
    const meaning = data.semantic ? { what, comments: query.comments } : { what: null, comments: false };
    const next = { ...query, q: text.trim(), ...meaning };
    if (!hasCondition(next)) return input.current?.focus();
    closeSearch();
    navGo(searchPage(resultSource(next, data, fallbackSource), writeQuery(next)));
  };

  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    if (isComposing(event.nativeEvent)) return;
    const at = event.currentTarget;
    if (event.key === 'ArrowDown' && list.length) setHi(Math.min(list.length - 1, hi + 1));
    else if (event.key === 'ArrowUp' && list.length) setHi(Math.max(only ? 0 : -1, hi - 1));
    else if (event.key === 'Enter') {
      const chosen = list[hi];
      if (hi >= 0 && chosen) pick(chosen);
      else if (!only) submit();
    } else if (event.key === 'Escape') {
      event.stopPropagation();
      if (picking) endPick();
      else closeSearch();
    } else if (event.key === 'Backspace' && !picking && at.selectionStart === 0 && at.selectionEnd === 0 && dropLast(query)) {
      update({ query: dropLast(query)! });
    } else return;
    event.preventDefault();
  };

  const sourceName = (id: string) => names.source(id) ?? id;
  // 分类、作者的名字是用户、作者自己起的（写法检查不管，data-content）
  const chip = (kind: Kind, label: string, lead: { icon?: IconName; avatar?: ReactNode }) => (
    <span key={kind} className="search-chip-wrap" data-content={kind === 'author' || kind === 'category' ? '' : undefined}>
      <Tag
        className="search-chip"
        icon={lead.icon}
        lead={lead.avatar}
        keepFocus
        onRemove={() => update({ query: remove(query, kind) })}
        removeLabel={`移除${KIND_NAME[kind]}：${label}`}
      >
        {label}
      </Tag>
    </span>
  );
  const author = query.author !== null ? data.authors.find((one) => one.author.id === query.author)?.author : undefined;
  const words = (only && !picking ? text.trim().slice(1) : text).trim();
  return (
    <>
      <div className="search-head">
        <PaletteTop className="search-top">
          <Icon name="search" size="lg" />
          {query.source !== null && chip('source', sourceName(query.source), { icon: sourceById(query.source)?.icon ?? 'search' })}
          {query.category !== null &&
            chip('category', names.category(query.category) ?? '分类', { icon: categoryIcon(data.categories.find((one) => one.id === query.category)) })}
          {query.author !== null &&
            chip('author', author?.name ?? names.author(query.author) ?? '作者', {
              avatar: author ? <Avatar src={author.avatar} name={author.name} seed={author.handle} size="xs" /> : undefined,
              icon: author ? undefined : 'people',
            })}
          {query.time !== null && chip('time', query.time, { icon: 'clock' })}
          <BigInput
            ref={input}
            className="search-input"
            aria-label="搜索关键词"
            spellCheck={false}
            value={text}
            placeholder={placeholder(query, picking, names)}
            onChange={(event) => update({ text: event.target.value })}
            onKeyDown={key}
          />
        </PaletteTop>
        <div className="search-adds">
          {addable(query, data).map((kind) => (
            <AddTag key={kind} pressed={picking === kind} keepFocus onClick={() => (picking === kind ? endPick() : startPick(kind))}>
              {KIND_NAME[kind]}
            </AddTag>
          ))}
        </div>
        {data.semantic && <MeaningRow shell={shell} query={query} data={data} fallbackSource={fallbackSource} onChange={(next) => update({ query: next })} />}
      </div>
      <PaletteList className="search-sug">
        {list.length
          ? list.map((one, n) => (
              <PaletteRow
                key={rowKey(one)}
                lead={rowLead(one)}
                avatar={one.kind === 'author'}
                title={
                  <span data-content={one.kind === 'author' || one.kind === 'category' ? '' : undefined}>
                    <Marked text={suggestionName(one)} words={words ? [words] : []} />
                  </span>
                }
                sub={one.kind === 'author' ? `作者 · ${sourceName(one.source)}` : KIND_NAME[one.kind]}
                hi={n === hi}
                onPick={() => pick(one)}
                onHover={() => setHi(n)}
              />
            ))
          : only && <PaletteEmpty>没有匹配的{KIND_NAME[only]}</PaletteEmpty>}
      </PaletteList>
      <PaletteFoot>
        <span>
          <Keycap>↩</Keycap>搜索
        </span>
        <span>
          <Keycap>↑</Keycap>
          <Keycap>↓</Keycap>选择
        </span>
        <span className="grow" />
        <span>@ 查找作者 · # 查找分类</span>
        <span>
          <Keycap>esc</Keycap>关闭
        </span>
      </PaletteFoot>
    </>
  );
}

const rowKey = (one: Suggestion) =>
  one.kind === 'author' ? `a${one.source}/${one.author.id}` : one.kind === 'category' ? `c${one.category.id}` : one.kind === 'time' ? `t${one.time}` : `s${one.source.id}`;

function rowLead(one: Suggestion) {
  if (one.kind === 'author') return <Avatar src={one.author.avatar} name={one.author.name} seed={one.author.handle} size="xs" />;
  const name = one.kind === 'category' ? categoryIcon(one.category) : one.kind === 'time' ? 'clock' : (sourceById(one.source.id)?.icon ?? 'search');
  return <Icon name={name} size="md" />;
}
