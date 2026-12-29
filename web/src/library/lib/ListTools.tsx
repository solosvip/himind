// 工具栏右边多出来的那几样：知识点能按字找、只看一类；选题看未写、已写、已过时里的一种，再加一颗星只看标了星的。
import type { ReactNode } from 'react';
import type { WindowShell } from '../../bridge';
import { useDirections } from '../../knowledge';
import { CapButton, Capsule, openMenu, SearchField, Segmented } from '../../parts';
import { ALL, setFilter, useFilter } from './filter';
import { IDEA_STATES } from './ideaWords';

interface Choice<V extends string> {
  value: V;
  label: string;
}

const KINDS: readonly Choice<string>[] = [ALL, '做法', '数据', '事实', '观点'].map((one) => ({ value: one, label: one }));

interface OnlyProps<V extends string> {
  choices: readonly Choice<V>[];
  value: V;
  onPick(next: V): void;
  /** 挨着它的别的按钮：收起来时一起装进那一颗胶囊 */
  more?: ReactNode;
  /** 摆开也不宽：工具栏再窄一截才收 */
  short?: boolean;
}

/** 只看哪一类：放得下就一排摆开，工具栏挤的时候收成一颗按钮、点开是菜单（两样里只显出一样）。头一样是平时的样子，挑了别的按钮才亮 */
function Only<V extends string>({ choices, value, onPick, more, short }: OnlyProps<V>) {
  const size = short ? ' kb-only-short' : '';
  const menu = (event: { currentTarget: HTMLElement }) =>
    openMenu(
      event.currentTarget,
      choices.map((one) => ({ label: one.label, checked: one.value === value, radio: true, onSelect: () => onPick(one.value) })),
      { align: 'end' },
    );
  return (
    <>
      <div className={`kb-only-wide${size}`}>
        <Segmented label="只看" options={choices} value={value} onChange={onPick} />
        {more && <Capsule>{more}</Capsule>}
      </div>
      <Capsule className={`kb-only-narrow${size}`}>
        <CapButton
          icon="filter"
          label={`只看：${choices.find((one) => one.value === value)?.label ?? ''}`}
          pressed={value !== choices[0]?.value}
          aria-haspopup="menu"
          onClick={menu}
        />
        {more}
      </Capsule>
    </>
  );
}

export function ListTools({ shell, id }: { shell: WindowShell; id: string }) {
  const { directions } = useDirections(shell);
  const { only, q, state, starred } = useFilter(id);
  const direction = directions?.phase === 'ready' ? directions.value.directions.find((one) => one.id === id) : undefined;
  if (direction?.use === 'look') {
    return (
      <>
        <SearchField className="kb-find" surface="glass" label="查找说法" placeholder="查找说法" value={q} onChange={(next) => setFilter(id, { q: next })} />
        <Only choices={KINDS} value={only} onPick={(next) => setFilter(id, { only: next })} />
      </>
    );
  }
  // 一条都还没有：没什么可挑的
  if (direction?.use !== 'pick' || !direction.entries) return null;
  const star = (
    <CapButton icon={starred ? 'starFill' : 'star'} tone="star" label="只看已标星" pressed={starred} onClick={() => setFilter(id, { starred: !starred })} />
  );
  return <Only choices={IDEA_STATES} value={state} onPick={(next) => setFilter(id, { state: next })} more={star} short />;
}
