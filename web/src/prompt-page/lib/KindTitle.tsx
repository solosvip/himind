// 工具栏上的标题「图片 视频 前端 文字」：这一页就在这儿换着看四类，一直写着，每个字后面淡淡写着几条（搜着、筛着时是搜到几条）。← → 换着走。
// 滚下去以后，隔一条细线写滚到哪一组了。窗口窄了先收它，再收条数，四个名字总留着。
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import { PROMPT_KINDS, type WindowShell } from '../../bridge';
import { PROMPTS } from '../../nav';
import { inView, KIND_NAMES, shelfName, tucked, usePrompts } from '../../prompts';
import { countText } from '../../shared';
import './kindTitle.css';

/** 下面那一面的 id：这一排换的是它 */
export const PAGE_BODY = 'prompts-body';

export function KindTitle({ shell }: { shell: WindowShell }) {
  const { view, store, state, found } = usePrompts(shell), { kind: now, at, bin } = view, root = useRef<HTMLSpanElement>(null);
  // 一条都没存过的不写条数；存过、没搜到的写 0
  const all = inView(state, view), kept = new Set(all.filter((one) => !tucked(all, one)).map((one) => one.kind));
  const onKeyDown = (event: KeyboardEvent) => {
    const by = event.key === 'ArrowRight' ? 1 : event.key === 'ArrowLeft' ? -1 : 0, next = PROMPT_KINDS[PROMPT_KINDS.indexOf(now) + by];
    if (!by) return;
    event.preventDefault();
    event.stopPropagation();
    if (!next) return;
    store.turn(next);
    root.current?.querySelector<HTMLElement>(`[data-kind="${next}"]`)?.focus();
  };
  return (
    <>
      <span className="prompt-said">{PROMPTS}</span>
      <span ref={root} className="prompt-kinds" role="tablist" aria-label="提示词的类型" onKeyDown={onKeyDown}>
        {PROMPT_KINDS.map((kind) => (
          <button key={kind} type="button" role="tab" className="part-focus" data-kind={kind} aria-selected={kind === now} aria-controls={PAGE_BODY}
            tabIndex={kind === now ? 0 : -1} onClick={() => store.turn(kind)}>
            {KIND_NAMES[kind]}
            {kept.has(kind) && <span>{countText(found[kind].length, ' ')}</span>}
          </button>
        ))}
      </span>
      <Where name={bin ? '废纸篓' : at === null ? '' : shelfName(at, state.categories)} />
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
