// 选中那个来源的各部分（新原型 范围栏.js）：全部（右边一共几条）、尚未归类、分类、隔开的废纸篓（几条跟着第 15 张工单）。
// 尚未归类（待定第 31 张）：这个来源里一个分类都没进的，右边是还剩几条；不是一个真的分类，不能改名、删掉、拖东西进去，也不跟着分类拖动排序。
// 分类（第 13 张工单）：小标题「分类」右边一颗「＋」新建；每个分类一行（它自己的图标、名字、这个来源里几条），点了看这个分类；
// 悬停时数字的位置换成「⋯」（重命名、更换图标、分类说明、删除分类，右键也是这个菜单：立即生效，提示条上能撤销）；按住一行直接拖能换顺序（sortable）。改名、新建时那一行原地变成输入框，
// 新建好了去看这个新分类。
// 分类能再分一层（快速决策和技能第 09、16 张）：子分类在上一层下面，往里缩一格，各有各的数字；点上一层看到下面全部的，点子分类只看它自己的。
// 打开时都收着，点一下上一层的名字展开、再点一下收起（openBranches）；拖着内容停在它上面自己展开（dragPeek）。「⋯」里能新建子分类、移到别的分类下面；删掉有子分类的，下一级里选子分类怎么办。
// 列的是这个来源用的那一套（图片页第 02 张）：图片、GitHub 各有自己的，别的来源共用一套——在它们之间换，分类还是这几个、这个顺序，数字换成那个来源里的。
// 拖着内容时（dragging）分类各行是落点，最后多出一行「拖到这里新建分类」；平时它不在。
// 分类下面、废纸篓上面是作者那一节（第 14 张工单，AuthorRows）。
// 选着的那一行要完整露出来（直接进废纸篓、进一个靠下的分类时，那一行可能在下面看不见的地方）。
import { useLayoutEffect, useRef } from 'react';
import type { Authors } from '../../authors';
import type { Category } from '../../bridge';
import { branches, categoryIcon, childIds, homesFor, openIconPicker, openNotePanel, type Categories } from '../../categories';
import { ARCHIVE, categoryOf, categoryPage, navGo, pageKey, TRASH, UNSORTED, unsortedPage, type Page } from '../../nav';
import { NavRow, openMenu, RowButton, useSortable, type MenuEntry } from '../../parts';
import { allTitle, type Source } from '../../sources';
import { AuthorRows } from './AuthorRows';
import { useDragPeek } from './dragPeek';
import { NameEdit } from './NameEdit';
import type { OpenBranches } from './openBranches';

export interface ScopeColumnProps {
  page: Page;
  source: Source;
  /** 这个来源一共几条 */
  total: number;
  /** 这个来源的废纸篓里几条 */
  trashed: number;
  /** 归档的几个（只有 GitHub 有这一行） */
  archived: number;
  /** 这个来源里尚未归类几条 */
  unsorted: number;
  categories: Categories;
  /** 这个来源里各分类几条 */
  counts: ReadonlyMap<number, number>;
  /** 哪几个有子分类的展开着 */
  branchesOpen: OpenBranches;
  /** 正拖着内容：分类是落点，多出「拖到这里新建分类」 */
  dragging: boolean;
  /** 拖着的内容现在在哪个落点上；不在是 null */
  dragOver: string | null;
  /** 这个来源的作者 */
  authors: Authors;
}

export function ScopeColumn(props: ScopeColumnProps) {
  const { page, source, total, trashed, archived, unsorted, categories, counts, branchesOpen, dragging, dragOver, authors } = props;
  const list = useRef<HTMLDivElement>(null);
  const here = pageKey(page);
  const { editing } = categories;
  useSortable(list, { onMove: (_, to, id) => categories.move(Number(id), to), disabled: editing !== null });
  useLayoutEffect(() => {
    list.current?.querySelector('[aria-current]')?.scrollIntoView({ block: 'nearest' });
  }, [here]);

  const tree = categories.list ?? [];
  const peek = useDragPeek({ tree, isOpen: branchesOpen.has, dragging, over: dragOver });
  const go = (to: Page) => navGo(to, { root: true });
  const all: Page = { source: page.source, path: [] };
  const trash: Page = { source: page.source, path: [TRASH] };
  const archive: Page = { source: page.source, path: [ARCHIVE] };
  const loose = unsortedPage(page.source);

  // 右键从鼠标那一点展开，「⋯」贴着它展开；换图标的面板一律贴着这一行
  const more = (category: Category, row: HTMLElement, at: HTMLElement | { x: number; y: number }) =>
    openMenu(
      at,
      [
        { label: '重命名', icon: 'pencil', onSelect: () => categories.startRename(category.id) },
        { label: '更换图标', icon: 'grid', onSelect: () => openIconPicker(row, { category, onPick: (icon) => void categories.setIcon(category.id, icon) }) },
        { label: '分类说明', icon: 'info', onSelect: () => openNotePanel(row, { category, onSave: (note) => categories.setNote(category.id, note) }) },
        ...placing(category),
        { kind: 'separator' },
        ...shelving(category),
        removing(category),
      ],
      { align: 'end' },
    );

  /** 上下两层的：最上层的能新建子分类；自己没有子分类的能挪到别的分类下面，子分类还能挪回最上层 */
  const placing = (category: Category): MenuEntry[] => {
    const homes: MenuEntry[] = homesFor(category, tree).map((one) => ({
      label: one.name,
      icon: categoryIcon(one),
      onSelect: () => {
        // 挪到收着的下面，展开给人看它去了哪儿
        branchesOpen.open(one.id);
        void categories.moveUnder(category.id, one.id);
      },
    }));
    if (category.parent === null) {
      const add: MenuEntry = { label: '新建子分类', icon: 'plus', onSelect: () => categories.startNew(category.id) };
      return homes.length ? [add, { label: '移到', icon: 'arrowRight', submenu: homes }] : [add];
    }
    const top: MenuEntry = { label: '最上层', icon: 'stack', onSelect: () => void categories.moveUnder(category.id, null) };
    return [{ label: '移到', icon: 'arrowRight', submenu: homes.length ? [top, { kind: 'separator' }, ...homes] : [top] }];
  };

  /** 停用（GitHub 的分类才有，GitHub这条线第 17 张）：里面有项目的，下一级里选搬到哪个分类；停用的在设置「GitHub」里再启用 */
  const shelving = (category: Category): MenuEntry[] => {
    if (category.source !== 'github') return [];
    const gone = [category.id, ...childIds(category.id, tree)], n = counts.get(category.id) ?? 0;
    const shelve = (to: Category | null) =>
      void categories.shelve(category, to).then((had) => had && gone.some((id) => id === categoryOf(page)) && go(to ? categoryPage(page.source, to.id) : all));
    const entry = { label: '停用分类', icon: 'archive' } as const;
    if (!n) return [{ ...entry, onSelect: () => shelve(null) }];
    const homes: MenuEntry[] = tree.filter((one) => !gone.includes(one.id))
      .map((one) => ({ label: categories.pathOf(one), icon: categoryIcon(one), onSelect: () => shelve(one) }));
    const loose: MenuEntry = { label: UNSORTED, icon: 'inbox', onSelect: () => shelve(null) };
    return [{ ...entry, submenu: [{ kind: 'heading', label: `将 ${n} 个项目移到` }, ...homes, ...(homes.length ? [{ kind: 'separator' } as const] : []), loose] }];
  };

  const removing = (category: Category): MenuEntry => {
    const under = childIds(category.id, tree);
    const remove = (children: boolean) => {
      const gone: (number | 'none' | null)[] = children ? [category.id, ...under] : [category.id];
      // 正看着它：删掉以后回到这个来源的全部（「‹」退回去是「没有这个分类了」，不会又被送走）
      void categories.remove(category, children).then((had) => had && gone.includes(categoryOf(page)) && go(all));
    };
    const entry = { label: '删除分类', icon: 'trash', danger: true } as const;
    if (under.length === 0) return { ...entry, onSelect: () => remove(false) };
    return {
      ...entry,
      submenu: [
        { label: '仅删除此分类', detail: '子分类移到最上层', onSelect: () => remove(false) },
        { label: '连同子分类一起删除', detail: '其中的内容均保留', danger: true, onSelect: () => remove(true) },
      ],
    };
  };

  /** 新建的那一行输入框；parent 是建在哪个分类下面 */
  const adding = (parent?: number) => (
    <NameEdit
      key="new"
      value=""
      sub={parent !== undefined}
      onCancel={categories.stopEditing}
      onDone={(name) => {
        categories.stopEditing();
        void categories.create(name, { parent }).then((made) => made && go(categoryPage(page.source, made.value.id)));
      }}
    />
  );

  /** expanded：有子分类的写现在开没开；它由外面那一块带着一起拖着排顺序 */
  const row = (category: Category, expanded?: boolean) => {
    if (editing?.kind === 'rename' && editing.id === category.id) {
      return (
        <NameEdit
          key={category.id}
          value={category.name}
          sub={category.parent !== null}
          onCancel={categories.stopEditing}
          onDone={(name) => {
            categories.stopEditing();
            if (name !== category.name) void categories.rename(category.id, name);
          }}
        />
      );
    }
    const to = categoryPage(page.source, category.id);
    const n = counts.get(category.id) ?? 0;
    return (
      <div
        key={category.id}
        className="sb-cat"
        data-sub={category.parent === null ? undefined : ''}
        data-sort={expanded === undefined ? category.id : undefined}
        data-drop={`cat:${category.id}`}
        data-drop-name={category.name}
        onContextMenu={(event) => {
          event.preventDefault();
          more(category, event.currentTarget, { x: event.clientX, y: event.clientY });
        }}
      >
        <NavRow
          icon={categoryIcon(category)}
          label={category.name}
          count={n}
          data-scope={`分类/${category.id}`}
          expanded={expanded}
          selected={pageKey(to) === here}
          onClick={() => {
            if (expanded !== undefined) branchesOpen.toggle(category.id);
            go(to);
          }}
        />
        <RowButton
          className="sb-more"
          size="sm"
          icon="more"
          label="更多"
          data-no-sort=""
          onClick={(event) => more(category, event.currentTarget.closest<HTMLElement>('.sb-cat')!, event.currentTarget)}
        />
      </div>
    );
  };

  return (
    <div className="sb-scope" ref={list} data-dragging={dragging || undefined} data-drop-scroll="">
      <NavRow icon="stack" label={allTitle(source)} count={total} data-scope="" selected={pageKey(all) === here} onClick={() => go(all)} />
      <NavRow icon="inbox" label={UNSORTED} count={unsorted} data-scope={UNSORTED} selected={pageKey(loose) === here} onClick={() => go(loose)} />
      <div className="sb-sec sb-sec-cat">
        <span>分类</span>
        <RowButton size="sm" icon="plus" label="新建分类" data-new-category="" onClick={() => categories.startNew()} />
      </div>
      {branches(tree).map(({ category, children }) => {
        const naming = editing?.kind === 'new' && editing.parent === category.id;
        if (children.length === 0 && !naming) return row(category);
        const open = branchesOpen.has(category.id) || peek.has(category.id) || naming;
        return (
          <div key={category.id} className="sb-branch" data-sort={category.id}>
            {row(category, open)}
            <div className="sb-kids" data-open={open || undefined} inert={!open}>
              <div>
                {children.map((child) => row(child))}
                {naming && adding(category.id)}
              </div>
            </div>
          </div>
        );
      })}
      {editing?.kind === 'new' && editing.parent === undefined && adding()}
      {dragging && (
        <div className="sb-cat sb-drop-new" data-drop="newcat">
          <NavRow icon="plus" label="拖到此处新建分类" tabIndex={-1} />
        </div>
      )}
      <AuthorRows page={page} source={source} authors={authors} />
      <div className="sb-scope-gap">
        {source.look === 'project' && (
          <div className="sb-trash" data-drop="archive" data-drop-name="归档">
            <NavRow icon="archive" label="归档" count={archived} data-scope={ARCHIVE} selected={pageKey(archive) === here} onClick={() => go(archive)} />
          </div>
        )}
        {/* 拖着内容时它也是落点：拖上去是移到废纸篓（第 15 张工单） */}
        <div className="sb-trash" data-drop="trash" data-drop-name="废纸篓">
          <NavRow icon="trash" label="废纸篓" count={trashed} data-scope={TRASH} selected={pageKey(trash) === here} onClick={() => go(trash)} />
        </div>
      </div>
    </div>
  );
}
