// 工具栏右边：只看标星、只看哪个模型的、搜索。几类一起搜，模型各类各挑各的。用不上的不出来：一条都没有时没有标星和模型，
// 都没写明模型的没有模型那颗，几类全空时搜索也没有。在废纸篓里只有搜索，搜的是里面的。
import { useEffect, useRef, useState } from 'react';
import type { WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { CapButton, Capsule, openMenu, SearchField } from '../../parts';
import { inView, KIND_NAMES, modelsOf, usePrompts, type ViewStore } from '../../prompts';
import { useKeyText } from '../../shortcuts';

import './promptTools.css';

const ALL = '全部模型';
/** 停手多久才搜 */
const TYPE_MS = 140;

export function PromptTools({ shell }: { shell: WindowShell }) {
  const { state, view, store } = usePrompts(shell), { kind, starred, bin } = view, model = view.models[kind], all = inView(state, view);
  const here = bin ? [] : all.filter((one) => one.kind === kind), models = modelsOf(here, kind), key = useKeyText();
  const only = (next: string | null) => store.narrow({ models: { ...view.models, [kind]: next } });
  const menu = (at: HTMLElement) =>
    openMenu(at, [
      { label: ALL, radio: true, checked: model === null, value: String(here.length), onSelect: () => only(null) },
      ...models.map(({ name, count }) => ({ label: name, radio: true, checked: name === model, value: String(count), onSelect: () => only(name) })),
    ], { align: 'end' });
  return (
    <>
      {here.length > 0 && (
        <Capsule>
          <CapButton icon={starred ? 'starFill' : 'star'} label={starred ? '显示全部' : '只看标星'} tone="star" pressed={starred}
            onClick={() => store.narrow({ starred: !starred })} />
        </Capsule>
      )}
      {models.length > 0 && (
        <Capsule className="prompt-model">
          <CapButton label={`${KIND_NAMES[kind]}提示词的模型`} aria-haspopup="menu" data-on={model !== null || undefined}
            onClick={(event) => menu(event.currentTarget)}>
            <Icon name="filter" />
            <span>{model ?? ALL}</span>
            <Icon name="chevronD" size="sm" />
          </CapButton>
        </Capsule>
      )}
      {all.length > 0 && <Find label={bin ? '搜索废纸篓' : '搜索提示词'} q={view.q} store={store} shortcut={key('find')} />}
    </>
  );
}

/** 打字停一下就搜，拼音没拼完的不搜 */
function Find({ label, q, store, shortcut }: { label: string; q: string; store: ViewStore; shortcut: string | undefined }) {
  const [text, setText] = useState(q), timer = useRef(0), spelling = useRef(false), sent = useRef(q);
  // 别处把搜的字清掉了（Esc、点了侧栏的一组）
  if (q !== sent.current) {
    sent.current = q;
    if (text !== q) setText(q);
  }
  useEffect(() => () => window.clearTimeout(timer.current), []);
  const search = (next: string, wait: number) => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => {
      if (spelling.current || next === sent.current) return;
      sent.current = next;
      store.narrow({ q: next });
    }, wait);
  };
  return (
    <SearchField className="prompt-find" surface="glass" label={label} placeholder={label} shortcut={shortcut} value={text} spellCheck={false}
      onCompositionStart={() => void (spelling.current = true)}
      onCompositionEnd={(event) => {
        spelling.current = false;
        search(event.currentTarget.value, 0);
      }}
      onChange={(next) => {
        setText(next);
        search(next, next ? TYPE_MS : 0);
      }} />
  );
}

/** ⌘F：光标放进搜索框、选中里面的字；这会儿没有搜索框的回 false */
export function focusPromptFind(): boolean {
  const input = document.querySelector<HTMLInputElement>('.prompt-find input');
  input?.focus({ preventScroll: true });
  input?.select();
  return input !== null;
}
