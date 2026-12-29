// 左栏下半那一组「知识库」：拆解方向一个一行（开着的，和关了但拆出过东西的），右边是拆出了几个（选题只数没写的）。点一下看它的列表。
// 拆出来的都长在知识树上的那一样（自带的「知识点」）不列：树上每一句的依据里、那条收藏的详情里看得到。
import type { Direction, WindowShell } from '../../bridge';
import { directionIcon } from '../../icons';
import { useDirections, useEntryDirection } from '../../knowledge';
import { kbPage, navGo, type Page } from '../../nav';
import { NavRow } from '../../parts';

/** 列表页、条目页在哪个方向上（左栏那一行亮着）；别的页没有 */
export function useDirectionAt(shell: WindowShell, page: Page): string | undefined {
  const [kind, id] = page.path;
  const ofEntry = useEntryDirection(shell, kind === 'entry' ? id : undefined);
  return kind === 'list' ? id : ofEntry;
}

const listed = (directions: readonly Direction[]) => directions.filter((one) => !one.onTree && (one.on || one.entries > 0));

/** at：现在在哪个方向上 */
export function DirectionRows({ shell, at }: { shell: WindowShell; at: string | undefined }) {
  const { directions } = useDirections(shell);
  if (directions?.phase !== 'ready') return null;
  return (
    <>
      {listed(directions.value.directions).map((one) => (
        <NavRow
          key={one.id}
          icon={directionIcon(one.icon)}
          label={one.name}
          count={(one.ideas ? one.ideas.unwritten : one.entries) || undefined}
          selected={at === one.id}
          data-kb-row={one.id}
          onClick={() => navGo(kbPage(['list', one.id]), { root: true })}
        />
      ))}
    </>
  );
}
