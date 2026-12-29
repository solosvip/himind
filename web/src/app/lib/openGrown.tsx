// 详情最底下那本书点开的小面板（item-info 的 GrownPanel）接到窗口上：知识库变了跟着变；点了哪一样，先关面板再走。
import { useEffect } from 'react';
import type { WindowShell } from '../../bridge';
import { GrownPanel } from '../../item-info';
import { useGrown } from '../../knowledge';
import { removeEntries } from '../../library';
import { kbPage, navGo, originalPage } from '../../nav';
import { openPanel } from '../../parts';
import { openTopic } from '../../topic-page';

/** key 是哪条收藏；onSave 开「存到知识库」的小窗 */
export function openGrown(shell: WindowShell, key: string, at: HTMLElement, onSave: () => void): void {
  openPanel(at, (close) => <Here {...{ shell, itemKey: key, onSave, close }} />, { align: 'end', label: '已拆出的内容' });
}

function Here({ shell, itemKey, onSave, close }: { shell: WindowShell; itemKey: string; onSave(): void; close(): void }) {
  const grown = useGrown(shell, itemKey), some = !!grown?.entries.length;
  // 开着的时候在别处都移出去了：没有可看的，收掉
  useEffect(() => {
    if (!some) close();
  }, [some]);
  if (!grown || !some) return null;
  const go = <A extends unknown[]>(run: (...of: A) => void) => (...of: A) => {
    close();
    run(...of);
  };
  return (
    <GrownPanel
      grown={grown}
      onTopic={go(openTopic)}
      onWaiting={go(() => navGo(kbPage(['waiting'])))}
      onEntry={go((id: string) => navGo(kbPage(['entry', id])))}
      onOriginal={go((topic: string) => navGo(originalPage(itemKey, topic)))}
      onSave={go(onSave)}
      onRemove={go(() => void removeEntries(shell, grown.entries.filter((one) => one.direction.onTree).map((one) => one.id)))}
    />
  );
}
