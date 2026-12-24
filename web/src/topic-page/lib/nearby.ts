// 附近的主题：同一层的、相关的。「合并到…」「移到别的主题」现去要一次。
import type { Ref, Topic, WindowShell } from '../../bridge';
import { nearbyTopics } from './places';

export async function nearbyOf(shell: WindowShell, topic: Topic): Promise<Ref[]> {
  const parent = topic.path.at(-1)?.id;
  const page = parent ? await shell.knowledge.branch(parent) : null;
  return nearbyTopics(page?.ok ? page.value : null, topic.related.map((one) => one.topic), topic.id);
}
