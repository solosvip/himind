// 「移动到 › 别的主题下面」：挑这一页归在哪个主题下面。它自己、它下面的几页、它现在的上一页不列。
import type { Topic, WindowShell } from '../../bridge';
import { useTopicChoices, type Choice } from '../../knowledge';
import { openPanel, PickOne } from '../../parts';
import { parentsFor } from './places';

interface ParentsProps {
  shell: WindowShell;
  topic: Topic;
  onPick(choice: Choice): void;
}

function Parents({ shell, topic, onPick }: ParentsProps) {
  const all = useTopicChoices(shell);
  return <PickOne all={parentsFor(all, topic)} words={{ search: '查找主题', list: '归在哪个主题下面', none: '没有找到' }} onPick={onPick} />;
}

export function pickParent(shell: WindowShell, at: HTMLElement, topic: Topic, onPick: ParentsProps['onPick']) {
  openPanel(at, (close) => <Parents shell={shell} topic={topic} onPick={(choice) => (close(), onPick(choice))} />, { label: '归在哪个主题下面', align: 'end' });
}
