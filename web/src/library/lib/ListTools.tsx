// 工具栏右边多出来的那两样：知识点能按字找、只看一类；选题能只看标星的。
import type { WindowShell } from '../../bridge';
import { useDirections } from '../../knowledge';
import { SearchField, Segmented } from '../../parts';
import { ALL, STARRED, setFilter, useFilter } from './filter';

const KINDS = [ALL, '做法', '数据', '事实', '观点'];
const STARS = [ALL, STARRED];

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
      <Segmented
        label="只看"
        options={(use === 'look' ? KINDS : STARS).map((one) => ({ value: one, label: one }))}
        value={only}
        onChange={(next) => setFilter(id, { only: next })}
      />
    </>
  );
}
