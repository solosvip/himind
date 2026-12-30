// 「新建主题」放在哪、「移动到」哪个主题、几页放到哪下面：挑一个的小面板。候选从知识树里来。
import type { WindowShell } from '../../bridge';
import { branchChoices, useTopicChoices, useTree, type Choice } from '../../knowledge';
import { openPanel, PickOne } from '../../parts';

function Branches({ shell, near, onPick }: { shell: WindowShell; near: readonly string[]; onPick(choice: Choice): void }) {
  const { tree } = useTree(shell);
  if (tree.phase !== 'ready') return null;
  const words = { search: '查找分支', list: '新主题放在哪', none: '没有找到' };
  return <PickOne all={branchChoices(tree.value.trunks, near)} words={words} onPick={onPick} />;
}

function Topics({ shell, onPick }: { shell: WindowShell; onPick(choice: Choice): void }) {
  const all = useTopicChoices(shell);
  const { tree } = useTree(shell);
  if (tree.phase !== 'ready') return null;
  const words = { search: '查找主题', list: '移到哪个主题', none: '没有找到' };
  return <PickOne all={all} words={words} onPick={onPick} />;
}

/** 主干、分支在前，主题在后：一页能放在分支里，也能归在另一个主题下面 */
function Homes({ shell, near, onPick }: { shell: WindowShell; near: readonly string[]; onPick(choice: Choice): void }) {
  const topics = useTopicChoices(shell);
  const { tree } = useTree(shell);
  if (tree.phase !== 'ready') return null;
  const words = { search: '查找分支、主题', list: '放到哪下面', none: '没有找到' };
  return <PickOne all={[...branchChoices(tree.value.trunks, near), ...topics]} words={words} onPick={onPick} />;
}

export function pickBranch(shell: WindowShell, at: HTMLElement, near: readonly string[], onPick: (choice: Choice) => void) {
  openPanel(at, (close) => <Branches shell={shell} near={near} onPick={(choice) => (close(), onPick(choice))} />, { label: '新主题放在哪' });
}

export function pickTopic(shell: WindowShell, at: HTMLElement, onPick: (choice: Choice) => void) {
  openPanel(at, (close) => <Topics shell={shell} onPick={(choice) => (close(), onPick(choice))} />, { label: '移到哪个主题' });
}

export function pickHome(shell: WindowShell, at: HTMLElement, near: readonly string[], onPick: (choice: Choice) => void) {
  openPanel(at, (close) => <Homes shell={shell} near={near} onPick={(choice) => (close(), onPick(choice))} />, { label: '放到哪下面' });
}
