// 提示词那一页侧栏的下半截：图片、视频、文字各一行，右边一共几条；正看着的那一类下面列出它的各组，点一组滚到那里，滚到哪组哪一行亮着。
// 搜着、筛着时照旧列全部的（点一组就是放开了再去）；一类不到二十条不分组，下面就没有。
import { useEffect, useMemo, useRef } from 'react';
import { PROMPT_KINDS, type WindowShell } from '../../bridge';
import { NavRow, useNow } from '../../parts';
import { KIND_ICONS, KIND_NAMES, shelvesOf, usePrompts } from '../../prompts';
import { reveal } from './reveal';

const HOUR = 3_600_000;

export function PromptScope({ shell }: { shell: WindowShell }) {
  const { state, view, store } = usePrompts(shell), now = useNow(HOUR), { prompts, categories } = state;
  const scope = useRef<HTMLDivElement>(null);
  const kinds = useMemo(
    () =>
      PROMPT_KINDS.map((kind) => {
        const all = prompts.filter((one) => one.kind === kind);
        return { kind, count: all.length, shelves: shelvesOf(all, categories.filter((one) => one.kind === kind), false, now) };
      }),
    [prompts, categories, now],
  );
  useEffect(() => {
    const row = scope.current?.querySelector<HTMLElement>('[aria-current]');
    if (row) reveal(row);
  }, [view.kind, view.at]);
  return (
    <div className="sb-scope" ref={scope}>
      {kinds.map(({ kind, count, shelves }) => {
        const here = kind === view.kind;
        return (
          <div key={kind}>
            <NavRow icon={KIND_ICONS[kind]} label={KIND_NAMES[kind]} count={count} data-scope="" data-prompt-scope={kind}
              selected={here && view.at === null} onClick={() => store.go(kind)} />
            <div className="sb-kids" data-open={here || undefined} inert={!here}>
              <div>
                {shelves.map(({ key, name, prompts: its }) => key !== null && (
                  // 没有图标：名字和上一层的字对齐。分类能改名，写法检查不管
                  <NavRow key={key} lead={null} label={name} count={its.length} data-content="" data-prompt-scope={`${kind}/${key}`}
                    selected={here && view.at === key} onClick={() => store.go(kind, key)} />
                ))}
              </div>
            </div>
          </div>
        );
      })}
    </div>
  );
}
