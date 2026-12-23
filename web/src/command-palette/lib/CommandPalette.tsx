// ⌘K（第 1 段第 19 张工单，DESIGN.md「规模」，新原型 命令面板.js）：一个框找到作者、分类、内容，也能直接做事；和搜索面板一个框（parts 的 Palette）。
// 它管跳转和执行：回车、点一行就去那里或做那件事，面板关掉；不写搜索条件（那是搜索面板，最后一行「在全部内容中搜索」是去搜索结果）。
// 列哪些在 results.ts（纯函数）；打了字也问后台要最新的几条内容（停手一下再问，前一回没回来就作废），回来了插在「在全部内容中搜索」上面。
// ↑↓ 挑、回车做、Esc 关；字一变挑回第一行。用中文输入法打字时，选字的回车归输入法。
import { useEffect, useLayoutEffect, useRef, useState, type KeyboardEvent } from 'react';
import type { Item, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { Avatar, BigInput, isComposing, Keycap, Palette, PaletteEmpty, PaletteFoot, PaletteHeading, PaletteList, PaletteRow, PaletteTop } from '../../parts';
import { askedSource } from '../../sources';
import { closeCommandPalette, useCommandPalette } from './paletteStore';
import { MAX_FOUND, results, type Act, type PaletteData, type Row } from './results';
import './commandPalette.css';

/** 停手多久才问后台要内容（一直打字时不每个字问一回） */
export const FIND_DELAY = 120;

export interface CommandPaletteProps {
  /** 问后台要内容 */
  shell: Pick<Shell, 'page'>;
  /** 搜内容的来源 */
  source: string;
  data: Omit<PaletteData, 'found' | 'now'>;
  /** 选了一行：做这件事（面板已经关了） */
  onAct(act: Act): void;
}

export function CommandPalette(props: CommandPaletteProps) {
  const { open, turn } = useCommandPalette();
  return (
    <Palette open={open} onClose={closeCommandPalette} label="查找与操作" className="command-palette">
      {turn > 0 && <Panel key={turn} {...props} />}
    </Palette>
  );
}

function Panel({ shell, source, data, onAct }: CommandPaletteProps) {
  const [text, setText] = useState('');
  const [hi, setHi] = useState(0);
  const found = useFound(shell, source, text);
  const input = useRef<HTMLInputElement>(null);
  const groups = results(text, { ...data, found, now: new Date() });
  const rows = groups.flatMap((group) => group.rows);
  const at = Math.min(hi, rows.length - 1);

  useLayoutEffect(() => input.current?.focus(), []);

  const run = (row: Row | undefined) => {
    if (!row) return;
    closeCommandPalette();
    onAct(row.act);
  };
  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    if (isComposing(event.nativeEvent)) return;
    if (event.key === 'ArrowDown') setHi(Math.min(rows.length - 1, at + 1));
    else if (event.key === 'ArrowUp') setHi(Math.max(0, at - 1));
    else if (event.key === 'Enter') run(rows[at]);
    else if (event.key === 'Escape') {
      event.stopPropagation();
      closeCommandPalette();
    } else return;
    event.preventDefault();
  };

  let n = -1;
  return (
    <>
      <PaletteTop>
        <Icon name="search" size="lg" />
        <BigInput
          ref={input}
          className="command-input"
          aria-label="查找内容或操作"
          spellCheck={false}
          value={text}
          placeholder="查找作者、分类、内容，或输入要执行的操作"
          onChange={(event) => {
            setText(event.target.value);
            setHi(0);
          }}
          onKeyDown={key}
        />
        <Keycap>esc</Keycap>
      </PaletteTop>
      <PaletteList>
        {rows.length ? (
          groups.map((group) => (
            <div key={group.title || 'last'} role="group" aria-label={group.title || undefined}>
              {group.title && (
                // 组名可能是一条内容的开头、作者起的名字（写法检查不管）
                <PaletteHeading data-content={group.rows[0]?.act.kind === 'item' ? '' : undefined}>{group.title}</PaletteHeading>
              )}
              {group.rows.map((row) => {
                n += 1;
                const mine = n;
                // 作者、内容、分类的名字是作者、用户自己写的（写法检查不管）；作者、内容下面那行灰字里也有作者的名字
                const content = row.avatar !== undefined || row.key.startsWith('category');
                return (
                  <PaletteRow
                    key={row.key}
                    lead={row.avatar ? <Avatar src={row.avatar.src} name={row.avatar.name} size="xs" /> : <Icon name={row.icon ?? 'search'} size="md" />}
                    avatar={row.avatar !== undefined}
                    title={content ? <span data-content="">{row.title}</span> : row.title}
                    note={row.avatar && row.sub ? <span data-content="">{row.sub}</span> : row.sub}
                    shortcut={row.shortcut}
                    hi={mine === at}
                    onPick={() => run(row)}
                    onHover={() => setHi(mine)}
                  />
                );
              })}
            </div>
          ))
        ) : (
          <PaletteEmpty>未找到结果。可输入作者名的拼音首字母，例如 gjxam</PaletteEmpty>
        )}
      </PaletteList>
      <PaletteFoot>
        <span>
          <Keycap>↑</Keycap>
          <Keycap>↓</Keycap>选择
        </span>
        <span>
          <Keycap>↩</Keycap>打开
        </span>
        <span className="grow" />
        <span>支持拼音首字母</span>
      </PaletteFoot>
    </>
  );
}

/** 打了字：停手一下问后台要最新的几条内容；字又变了、面板关了，前一回作废 */
function useFound(shell: Pick<Shell, 'page'>, source: string, text: string): Item[] | null {
  const q = text.trim();
  const [found, setFound] = useState<{ q: string; items: Item[] } | null>(null);
  useEffect(() => {
    if (!q) return;
    let gone = false;
    const timer = setTimeout(() => {
      void shell.page({ source: askedSource(source), limit: MAX_FOUND, search: { q } }).then((reply) => {
        if (!gone && reply.ok) setFound({ q, items: reply.value.items });
      });
    }, FIND_DELAY);
    return () => {
      gone = true;
      clearTimeout(timer);
    };
  }, [shell, source, q]);
  return found?.q === q ? found.items : null;
}
