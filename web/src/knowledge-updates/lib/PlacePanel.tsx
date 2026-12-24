// 「新建主题」放在哪、「移动到」哪个主题：挑一个的小面板。候选从知识树里来；主题太多、树里没带名单的主干另要。
import { useEffect, useMemo, useState } from 'react';
import type { WindowShell } from '../../bridge';
import { useTree } from '../../knowledge';
import { openPanel, PickOne } from '../../parts';
import { branchChoices, loadTopics, topicChoices, type Choice } from './places';

function Branches({ shell, near, onPick }: { shell: WindowShell; near: readonly string[]; onPick(choice: Choice): void }) {
  const { tree } = useTree(shell);
  if (tree.phase !== 'ready') return null;
  const words = { search: '查找分支', list: '新主题放在哪', none: '没有找到' };
  return <PickOne all={branchChoices(tree.value.trunks, near)} words={words} onPick={onPick} />;
}

function Topics({ shell, onPick }: { shell: WindowShell; onPick(choice: Choice): void }) {
  const { tree } = useTree(shell);
  const trunks = tree.phase === 'ready' ? tree.value.trunks : undefined;
  const known = useMemo(() => topicChoices(trunks ?? []), [trunks]);
  const [more, setMore] = useState<readonly Choice[]>([]);
  useEffect(() => {
    let open = true;
    void Promise.all(known.missing.map((trunk) => loadTopics(shell, trunk))).then((found) => {
      if (open) setMore(found.flat());
    });
    return () => void (open = false);
  }, [shell, known]);
  if (!trunks) return null;
  const words = { search: '查找主题', list: '移到哪个主题', none: '没有找到' };
  return <PickOne all={[...known.choices, ...more]} words={words} onPick={onPick} />;
}

export function pickBranch(shell: WindowShell, at: HTMLElement, near: readonly string[], onPick: (choice: Choice) => void) {
  openPanel(at, (close) => <Branches shell={shell} near={near} onPick={(choice) => (close(), onPick(choice))} />, { label: '新主题放在哪' });
}

export function pickTopic(shell: WindowShell, at: HTMLElement, onPick: (choice: Choice) => void) {
  openPanel(at, (close) => <Topics shell={shell} onPick={(choice) => (close(), onPick(choice))} />, { label: '移到哪个主题' });
}
