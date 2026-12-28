// 最上面三个大字：图片、视频、文字，右上角各写着几条（搜着、筛着时是搜到几条）。← → 换着走。
// 滚下去以后工具栏上接着写三个小字，后面是滚到哪一组了（KindTitle）；读屏只念大的那三个，小的念成这一页的名字。
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import { PROMPT_KINDS, type PromptKind, type WindowShell } from '../../bridge';
import { PROMPTS } from '../../nav';
import { KIND_NAMES, shelfName, usePrompts, type Found } from '../../prompts';
import { countText } from '../../shared';
import './kindWords.css';

export interface KindWordsProps {
  now: PromptKind;
  found: Found;
  /** 各类一条都没存过的不写条数；存过、没搜到的写 0 */
  kept(kind: PromptKind): boolean;
  /** 下面那一块的 id */
  controls: string;
  onGo(kind: PromptKind): void;
}

export function KindWords({ now, found, kept, controls, onGo }: KindWordsProps) {
  const root = useRef<HTMLDivElement>(null);
  const onKeyDown = (event: KeyboardEvent) => {
    const by = event.key === 'ArrowRight' ? 1 : event.key === 'ArrowLeft' ? -1 : 0, next = PROMPT_KINDS[PROMPT_KINDS.indexOf(now) + by];
    if (!by) return;
    event.preventDefault();
    event.stopPropagation();
    if (!next) return;
    onGo(next);
    root.current?.querySelector<HTMLElement>(`[data-kind="${next}"]`)?.focus();
  };
  return (
    <div ref={root} className="prompt-kinds" data-prompt-kinds="" role="tablist" aria-label="提示词的类型" onKeyDown={onKeyDown}>
      {PROMPT_KINDS.map((kind) => (
        <button key={kind} type="button" role="tab" data-kind={kind} aria-selected={kind === now} aria-controls={controls} tabIndex={kind === now ? 0 : -1}
          onClick={() => onGo(kind)}>
          {KIND_NAMES[kind]}
          <sup>{kept(kind) && countText(found[kind].length, ' ')}</sup>
        </button>
      ))}
    </div>
  );
}

/** 工具栏的标题 */
export function KindTitle({ shell }: { shell: WindowShell }) {
  const { view, store, state } = usePrompts(shell), { kind, at, bin } = view;
  const name = bin ? '废纸篓' : at === null ? '' : shelfName(at, state.categories);
  return (
    <>
      <span className="prompt-said">{PROMPTS}</span>
      <span className="prompt-title" aria-hidden="true">
        {PROMPT_KINDS.map((one) => (
          <button key={one} type="button" data-kind={one} data-on={one === kind || undefined} tabIndex={-1} onClick={() => store.turn(one)}>
            {KIND_NAMES[one]}
          </button>
        ))}
        <Where name={name} />
      </span>
    </>
  );
}

/** 换了一组，名字淡着换：滚得快时不一闪一闪 */
function Where({ name }: { name: string }) {
  const [shown, setShown] = useState(name);
  useEffect(() => {
    const timer = window.setTimeout(() => setShown(name), 90);
    return () => clearTimeout(timer);
  }, [name]);
  return <span key={shown} className="prompt-where">{shown}</span>;
}
