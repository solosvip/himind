// 详情最底下那本书点开的小面板（item-info 的 GrownPanel）接到窗口上：知识库变了跟着变；点了哪一样，先关面板再走。
import { useEffect } from 'react';
import type { WindowShell } from '../../bridge';
import { GrownPanel } from '../../item-info';
import { changeKnowledge, useGrown, useTree } from '../../knowledge';
import { pickTopic } from '../../knowledge-updates';
import { removeEntries } from '../../library';
import { kbPage, navGo, originalPage } from '../../nav';
import { openPanel, showToast } from '../../parts';
import { openTopic } from '../../topic-page';

/** key 是哪条收藏；onSave 是再和助手整理一回 */
export function openGrown(shell: WindowShell, key: string, at: HTMLElement, onSave: () => void): void {
  const onPlace = (say: string, near: readonly string[]) =>
    pickTopic(shell, at, (to) => void place(shell, say, to), { near, label: '归入哪个主题', align: 'end' });
  openPanel(at, (close) => <Here {...{ shell, itemKey: key, onSave, onPlace, close }} />, { align: 'end', label: '已存到知识库的内容' });
}

/** 没上树的一句归入一个主题：说一声，去得了那一页，也能撤销 */
async function place(shell: WindowShell, id: string, to: { id: string; name: string }) {
  const done = await changeKnowledge(shell, { op: 'place', id, to: to.id });
  if (!done.ok) return showToast(`无法归入「${to.name}」：${done.message}`, { icon: 'alert' });
  const back = async () => {
    const undone = await changeKnowledge(shell, { op: 'undo', turn: done.value.turn });
    if (!undone.ok) showToast(`无法撤销：${undone.message}`, { icon: 'alert' });
  };
  const actions = [{ label: '撤销', onClick: () => void back() }, { label: '查看', onClick: () => openTopic(to.id) }];
  showToast(`已归入「${to.name}」`, { icon: 'book', actions });
}

interface HereProps {
  shell: WindowShell;
  itemKey: string;
  onSave(): void;
  /** near 是这一条已经长进去的几个主题 */
  onPlace(say: string, near: readonly string[]): void;
  close(): void;
}

function Here({ shell, itemKey, onSave, onPlace, close }: HereProps) {
  const grown = useGrown(shell, itemKey), some = !!grown?.entries.length;
  const { tree } = useTree(shell), room = tree.phase === 'ready' && tree.value.totals.topics > 0;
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
      onPlace={room ? go((say: string) => onPlace(say, grown.topics.map((one) => one.id))) : undefined}
      onEntry={go((id: string) => navGo(kbPage(['entry', id])))}
      onOriginal={go((topic: string) => navGo(originalPage(itemKey, topic)))}
      onSave={go(onSave)}
      onRemove={go(() => void removeEntries(shell, grown.entries.filter((one) => one.direction.onTree).map((one) => one.id)))}
    />
  );
}
