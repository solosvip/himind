// 知识库那一页侧栏的下半截（第 34 张工单，新原型 知识库.js 的 scope）：全部条目（右边几条）；分类（右边「＋」新建，一个分类一行，
// 右边是这个分类几条；悬停时数字的位置换成展开的小箭头，展开以后下面列出这个分类里的条目，点一条在右边打开它）；条目类型（各几条）。
// 知识库的分类按住直接拖能换顺序（展开着的连着下面的条目一起挪），和收藏的分类是两套顺序。
// 这一页列的是条目、不是收藏，没有收藏可拖，所以分类不是拖收藏的落点（拖条目挪分类还没做，见第 25 张清单）。
import { useLayoutEffect, useRef, useState } from 'react';
import type { Kb } from '../../bridge';
import { typeIcon, type KbStore } from '../../kb';
import { CATEGORY, KB_TYPE, kbPage, navGo, navOpen, pageKey, type Page } from '../../nav';
import { NavRow, RowButton, showToast } from '../../parts';
import { NameEdit } from './NameEdit';
import { useSortable } from './sortable';

export interface KbScopeProps {
  page: Page;
  kb: Kb;
  store: KbStore;
  /** 右边开着的那一条 */
  openId: number | null;
}

export function KbScope({ page, kb, store, openId }: KbScopeProps) {
  const list = useRef<HTMLDivElement>(null);
  const here = pageKey(page);
  const [open, setOpen] = useState<ReadonlySet<string>>(() => new Set());
  const [adding, setAdding] = useState(false);
  useSortable(list, {
    disabled: adding,
    onMove: (from, to) => {
      const dirs = [...kb.dirs];
      const [moved] = dirs.splice(from, 1);
      dirs.splice(to, 0, moved!);
      store.orderDirs(dirs);
    },
  });
  useLayoutEffect(() => {
    list.current?.querySelector('[aria-current]')?.scrollIntoView({ block: 'nearest' });
  }, [here]);
  const go = (to: Page) => navGo(to, { root: true });
  const count = (keep: (dir: string, type: string) => boolean) => kb.entries.filter((one) => keep(one.dir, one.type)).length;
  const toggle = (dir: string) =>
    setOpen((was) => {
      const now = new Set(was);
      if (now.has(dir)) now.delete(dir);
      else now.add(dir);
      return now;
    });
  const all = kbPage();
  return (
    <div className="sb-scope" ref={list}>
      <NavRow icon="library" label="全部条目" count={kb.entries.length} data-scope="" selected={pageKey(all) === here} onClick={() => go(all)} />
      <div className="sb-sec sb-sec-cat">
        <span>分类</span>
        <RowButton size="sm" icon="plus" label="新建分类" data-new-dir="" onClick={() => setAdding(true)} />
      </div>
      {kb.dirs.map((dir) => {
        const to = kbPage([CATEGORY, dir]);
        const entries = kb.entries.filter((one) => one.dir === dir);
        const expanded = open.has(dir) && entries.length > 0;
        return (
          <div key={dir} className="sb-kb-dir sb-branch" data-sort={dir}>
            <div className="sb-cat" data-expanded={expanded || undefined}>
              <NavRow icon="folder" label={dir} count={entries.length} data-scope={`分类/${dir}`} selected={pageKey(to) === here} onClick={() => go(to)} />
              <RowButton
                className="sb-more sb-tog"
                size="sm"
                icon="chevronR"
                label={expanded ? `收起「${dir}」` : `展开「${dir}」查看条目`}
                aria-expanded={expanded}
                disabled={!entries.length}
                data-no-sort=""
                onClick={() => toggle(dir)}
              />
            </div>
            {expanded && (
              <div className="sb-kb-kids">
                {entries.map((one) => (
                  <button
                    key={one.id}
                    type="button"
                    className="sb-kb-leaf part-focus"
                    data-entry={one.id}
                    data-no-sort=""
                    aria-current={one.id === openId ? 'true' : undefined}
                    onClick={() => navOpen(one.id)}
                  >
                    {one.title}
                  </button>
                ))}
              </div>
            )}
          </div>
        );
      })}
      {adding && (
        <NameEdit
          value=""
          onCancel={() => setAdding(false)}
          onDone={(name) => {
            setAdding(false);
            void store.createDir(name).then((made) => (made.ok ? go(kbPage([CATEGORY, name])) : showToast(made.message, { icon: 'alert' })));
          }}
        />
      )}
      <div className="sb-sec sb-sec-cat">
        <span>条目类型</span>
      </div>
      {kb.types.map((type) => {
        const to = kbPage([KB_TYPE, type]);
        return <NavRow key={type} icon={typeIcon(type)} label={type} count={count((_, t) => t === type)} data-scope={`类型/${type}`} selected={pageKey(to) === here} onClick={() => go(to)} />;
      })}
    </div>
  );
}
