// 工具栏右边多出来的那两样：知识点能按字找、只看一类；选题能只看标星的。
import type { WindowShell } from '../../bridge';
import { useDirections } from '../../knowledge';
import { CapButton, Capsule, openMenu, SearchField, Segmented } from '../../parts';
import { ALL, STARRED, setFilter, useFilter } from './filter';

const KINDS = [ALL, '做法', '数据', '事实', '观点'];
const STARS = [ALL, STARRED];

/** 只看哪一类：放得下就一排摆开，工具栏挤的时候收成一颗按钮、点开是菜单（两样里只显出一样） */
function Only({ id, choices, only }: { id: string; choices: readonly string[]; only: string }) {
  const pick = (next: string) => setFilter(id, { only: next });
  const menu = (event: { currentTarget: HTMLElement }) =>
    openMenu(
      event.currentTarget,
      choices.map((one) => ({ label: one, checked: one === only, onSelect: () => pick(one) })),
      { align: 'end' },
    );
  return (
    <>
      <div className="kb-only-wide">
        <Segmented label="只看" options={choices.map((one) => ({ value: one, label: one }))} value={only} onChange={pick} />
      </div>
      <Capsule className="kb-only-narrow">
        <CapButton icon="filter" label={`只看：${only}`} pressed={only !== ALL} aria-haspopup="menu" onClick={menu} />
      </Capsule>
    </>
  );
}

export function ListTools({ shell, id }: { shell: WindowShell; id: string }) {
  const { directions } = useDirections(shell);
  const { only, q } = useFilter(id);
  const use = directions?.phase === 'ready' ? directions.value.directions.find((one) => one.id === id)?.use : undefined;
  if (use !== 'look' && use !== 'pick') return null;
  return (
    <>
      {use === 'look' && (
        <SearchField className="kb-find" surface="glass" label="查找说法" placeholder="查找说法" value={q} onChange={(next) => setFilter(id, { q: next })} />
      )}
      <Only id={id} choices={use === 'look' ? KINDS : STARS} only={only} />
    </>
  );
}
