// 知识树停在一个主题上出的小卡里那几行：一句话，和最近存的三条收藏（名字由树那边写）。
import { useMemo } from 'react';
import type { WindowShell } from '../../bridge';
import { useTopic } from '../../knowledge';
import { From } from './From';
import './topicPage.css';
import './topicPeek.css';

const FEW = 3;

export function TopicPeek({ shell, id }: { shell: WindowShell; id: string }) {
  const { topic } = useTopic(shell, id);
  const now = useMemo(() => new Date(), [topic]);
  if (topic.phase === 'loading') return null;
  if (topic.phase === 'failed') return <p className="tp-peek-none">{topic.offline ? '无法连接后台。' : '无法读取这个主题。'}</p>;
  const { line, written, sources } = topic.value;
  const recent = [...sources].sort((a, b) => b.savedAt.localeCompare(a.savedAt));
  return (
    <div className="tp-peek">
      {(line || !written) && <p>{line ?? '这个主题还没有整理成正文。'}</p>}
      <ol>
        {recent.slice(0, FEW).map((item) => (
          <li key={item.key}>
            <From item={item} now={now} />
          </li>
        ))}
      </ol>
      {recent.length > FEW && <small>还有 {recent.length - FEW} 条</small>}
    </div>
  );
}
