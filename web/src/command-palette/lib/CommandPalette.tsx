// ⌘K（第 1 段第 19 张工单，DESIGN.md「规模」，新原型 命令面板.js）：一个框找到作者、分类、内容，也能直接做事；和搜索面板一个框（parts 的 Palette）。
// 它管跳转和执行：回车、点一行就去那里或做那件事，面板关掉；不写搜索条件（那是搜索面板，最后一行「在全部内容中搜索」是去搜索结果）。
// 列哪些在 results.ts（纯函数）；打了字也问后台要最新的几条内容、知识库里对得上的主题和条目（停手一下再问，前一回没回来就作废），
// 各到各的，插在「在全部内容中搜索」上面；选中的那一行记的是它自己，不是第几行，后到的排到它前面也不把它挤走。
// ↑↓ 挑、回车做、Esc 关；字一变挑回第一行。用中文输入法打字时，选字的回车归输入法。
import { useEffect, useLayoutEffect, useRef, useState, type KeyboardEvent } from 'react';
import type { Result, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Avatar, BigInput, isComposing, Keycap, Palette, PaletteEmpty, PaletteFoot, PaletteHeading, PaletteList, PaletteRow, PaletteTop } from '../../parts';
import { usePromptsShown } from '../../prompts';
import { askedSource } from '../../sources';
import { closeCommandPalette, useCommandPalette } from './paletteStore';
import { MAX_FOUND, results, SEARCH_ROW, type Act, type PaletteData, type Row } from './results';
import './commandPalette.css';

/** 停手多久才问后台要内容（一直打字时不每个字问一回） */
export const FIND_DELAY = 120;

export interface CommandPaletteProps {
  /** 问后台要内容、在知识库里找，有没有「提示词」那一页 */
  shell: Pick<WindowShell, 'page' | 'knowledge' | 'prompts' | 'subscribe'>;
  /** 搜内容的来源 */
  source: string;
  data: Omit<PaletteData, 'found' | 'known' | 'prompts' | 'now'>;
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
  /** 选中的那一行的 key；字刚变过、还没停在哪一行上是 null */
  const [hi, setHi] = useState<string | null>(null);
  const found = useFound(text, (q) => shell.page({ source: askedSource(source), limit: MAX_FOUND, search: { q } }), source)?.items ?? null;
  const known = useFound(text, (q) => shell.knowledge.find(q, { words: true }));
  const input = useRef<HTMLInputElement>(null);
  const groups = results(text, { ...data, found, known, prompts: usePromptsShown(shell), now: new Date() });
  const rows = groups.flatMap((group) => group.rows);
  const at = Math.max(0, rows.findIndex((row) => row.key === hi));
  const first = rows[0]?.key;

  useLayoutEffect(() => input.current?.focus(), []);
  // 停在头一行上
  useLayoutEffect(() => {
    if (hi === null && first && first !== SEARCH_ROW) setHi(first);
  }, [hi, first]);

  const run = (row: Row | undefined) => {
    if (!row) return;
    closeCommandPalette();
    onAct(row.act);
  };
  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    if (isComposing(event.nativeEvent)) return;
    if (event.key === 'ArrowDown') setHi(rows[Math.min(rows.length - 1, at + 1)]?.key ?? null);
    else if (event.key === 'ArrowUp') setHi(rows[Math.max(0, at - 1)]?.key ?? null);
    else if (event.key === 'Enter') run(rows[at]);
    else if (event.key === 'Escape') {
      event.stopPropagation();
      closeCommandPalette();
    } else return;
    event.preventDefault();
  };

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
            setHi(null);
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
                // 作者、内容、分类、主题、条目的名字是作者、用户自己写的（写法检查不管）；作者、内容下面那行灰字里也有作者的名字
                const content = row.avatar !== undefined || /^(category|topic|entry)-/.test(row.key);
                return (
                  <PaletteRow
                    key={row.key}
                    lead={row.avatar ? <Avatar src={row.avatar.src} name={row.avatar.name} size="xs" /> : <Icon name={row.icon ?? 'search'} size="md" />}
                    avatar={row.avatar !== undefined}
                    title={content ? <span data-content="">{row.title}</span> : row.title}
                    note={row.avatar && row.sub ? <span data-content="">{row.sub}</span> : row.sub}
                    sub={row.aside && <span data-content="">{row.aside}</span>}
                    shortcut={row.shortcut}
                    hi={row === rows[at]}
                    onPick={() => run(row)}
                    onHover={() => setHi(row.key)}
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

/** 打了字：停手一下问后台；字又变了、换了来源、面板关了，前一回作废 */
function useFound<T>(text: string, ask: (q: string) => Promise<Result<T>>, source?: string): T | null {
  const q = text.trim();
  const [found, setFound] = useState<{ q: string; value: T } | null>(null);
  const asking = useRef(ask);
  asking.current = ask;
  useEffect(() => {
    if (!q) return;
    let gone = false;
    const timer = setTimeout(() => {
      void asking.current(q).then((reply) => {
        if (!gone && reply.ok) setFound({ q, value: reply.value });
      });
    }, FIND_DELAY);
    return () => {
      gone = true;
      clearTimeout(timer);
    };
  }, [source, q]);
  return found?.q === q ? found.value : null;
}
