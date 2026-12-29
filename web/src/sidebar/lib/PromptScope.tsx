// 提示词那一页侧栏的下半截：图片、视频、前端、文字各一行，右边一共几条（收在一套里的几步不算）；正看着的那一类下面列出它的各组，点一组滚到那里，滚到哪组哪一行亮着。
// 搜着、筛着时照旧列全部的（点一组就是放开了再去）；一类不到二十条不分组，下面就没有。
// 分类能改（提示词第 06 张）：列着分组的那一类，行尾有「＋」新建；每个分类点右键、点「⋯」重命名、删除（「最近」「其他」不能）。
// 最下面是废纸篓：同一页，只看里面的。进去以后列着的分组照旧列着，点的那一行不会从鼠标底下跑掉。
import { useEffect, useMemo, useRef, useState, type MouseEvent } from 'react';
import { PROMPT_KINDS, type PromptCategory, type PromptKind, type WindowShell } from '../../bridge';
import { NavRow, openMenu, RowButton, useNow, type MenuAnchor } from '../../parts';
import { KIND_ICONS, KIND_NAMES, promptChanges, shelvesOf, tucked, usePrompts, type Shelf } from '../../prompts';
import { NameEdit } from './NameEdit';
import { reveal } from './reveal';

const HOUR = 3_600_000;

export function PromptScope({ shell }: { shell: WindowShell }) {
  const { state, view, store } = usePrompts(shell), now = useNow(HOUR), { prompts, trash, categories } = state;
  const scope = useRef<HTMLDivElement>(null), changes = useMemo(() => promptChanges(shell), [shell]);
  /** 正在写名字的：一个分类的编号，或者在哪一类里新建 */
  const [naming, setNaming] = useState<number | PromptKind | null>(null), done = () => setNaming(null);
  /** 哪一类下面列着分组 */
  const [listed, setListed] = useState(view.kind);
  if (!view.bin && listed !== view.kind) setListed(view.kind);
  const kinds = useMemo(
    () =>
      PROMPT_KINDS.map((kind) => {
        const all = prompts.filter((one) => one.kind === kind && !tucked(prompts, one));
        return { kind, count: all.length, shelves: shelvesOf(all, categories.filter((one) => one.kind === kind), false, now) };
      }),
    [prompts, categories, now],
  );
  useEffect(() => {
    const row = scope.current?.querySelector<HTMLElement>('[aria-current]');
    if (row) reveal(row);
  }, [view.kind, view.at, view.bin]);

  const create = async (kind: PromptKind, name: string) => {
    done();
    const made = await changes.addCategory(kind, name);
    if (made) store.go(kind, made.id);
  };
  const rename = (category: PromptCategory, name: string) => {
    done();
    if (name !== category.name) void changes.renameCategory(category, name);
  };
  const toBin = () => {
    // 先看眼下这一类的；里面没有这一类的，看有的那一类
    const has = (kind: PromptKind) => trash.some((one) => one.kind === kind);
    store.toBin(has(view.kind) ? view.kind : (PROMPT_KINDS.find(has) ?? view.kind));
  };

  const shelfRow = (kind: PromptKind, { key, name, prompts: its }: Shelf) => {
    if (key === null) return null;
    const category = categories.find((one) => one.id === key);
    if (category && naming === key) return <NameEdit key={key} value={name} onDone={(to) => rename(category, to)} onCancel={done} />;
    const row = (
      // 没有图标：名字和上一层的字对齐。分类能改名，写法检查不管
      <NavRow key={key} lead={null} label={name} count={its.length} data-content="" data-prompt-scope={`${kind}/${key}`}
        selected={kind === view.kind && view.at === key} onClick={() => store.go(kind, key)} />
    );
    if (!category || category.rest) return row;
    const more = (at: MenuAnchor) =>
      openMenu(at, [
        { label: '重命名', icon: 'pencil', onSelect: () => setNaming(category.id) },
        { kind: 'separator' },
        { label: '删除分类', icon: 'trash', danger: true, onSelect: () => void changes.removeCategory(category) },
      ], { align: 'end' });
    const onContextMenu = (event: MouseEvent) => {
      event.preventDefault();
      more({ x: event.clientX, y: event.clientY });
    };
    return (
      <div key={key} className="sb-cat" onContextMenu={onContextMenu}>
        {row}
        <RowButton className="sb-more" size="sm" icon="more" label="更多" onClick={(event) => more(event.currentTarget)} />
      </div>
    );
  };

  return (
    <div className="sb-scope" ref={scope}>
      {kinds.map(({ kind, count, shelves }) => {
        const open = kind === listed, shelved = open && shelves.some((one) => one.key !== null);
        // 新建的排在「其他」前面，写名字的那一行就开在那儿
        const rest = categories.find((one) => one.kind === kind && one.rest)?.id;
        const adding = shelved && naming === kind && <NameEdit key="new" value="" onDone={(name) => void create(kind, name)} onCancel={done} />;
        return (
          <div key={kind}>
            {/* 数字的位置让给「＋」的，才包成 sb-cat */}
            <div className={shelved ? 'sb-cat' : undefined}>
              <NavRow icon={KIND_ICONS[kind]} label={KIND_NAMES[kind]} count={count} data-scope="" data-prompt-scope={kind}
                selected={open && !view.bin && view.at === null} onClick={() => store.go(kind)} />
              {shelved && <RowButton className="sb-more" size="sm" icon="plus" label="新建分类" onClick={() => setNaming(kind)} />}
            </div>
            <div className="sb-kids" data-open={open || undefined} inert={!open}>
              <div>
                {shelves.flatMap((one) => (one.key === rest && adding ? [adding, shelfRow(kind, one)] : [shelfRow(kind, one)]))}
                {!shelves.some((one) => one.key === rest) && adding}
              </div>
            </div>
          </div>
        );
      })}
      <div className="sb-scope-gap">
        <NavRow icon="trash" label="废纸篓" count={trash.length} data-prompt-scope="trash" selected={view.bin} onClick={toBin} />
      </div>
    </div>
  );
}
