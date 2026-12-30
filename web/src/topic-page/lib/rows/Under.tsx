// 题目下面几行：又叫什么；最近一次变化是哪天、变了什么，点了滚到时间线；下面还有哪几页。
import type { Ref, Topic } from '../../../bridge';
import { withDates } from '../prose';
import { Spelled } from '../Spelled';
import { onText } from './rows';
import './timeLine.css';

export const Aka = ({ aliases }: Pick<Topic, 'aliases'>) => (aliases.length ? <p className="tp-aka">{`又叫 ${aliases.join('、')}`}</p> : null);

/** 几页的名字挨着列，点了去那一页；归在这一页下面的写去掉重字的短名 */
export const PageLinks = ({ pages, onOpen }: { pages: readonly (Ref & { short?: string | null })[]; onOpen(id: string): void }) => pages.map((one) => (
  <button key={one.id} type="button" className="part-focus" onClick={() => onOpen(one.id)}>
    {one.short ?? one.name}
  </button>
));

interface UnderProps {
  topic: Pick<Topic, 'timeline' | 'below'>;
  now: Date;
  onTimeLine(): void;
  onOpenTopic(id: string): void;
}

export function Under({ topic: { timeline, below }, now, onTimeLine, onOpenTopic }: UnderProps) {
  const last = timeline[0];
  if (!last && !below.length) return null;
  return (
    <dl className="tp-facts">
      {last && (
        <div>
          <dt>最近变化</dt>
          <dd>
            <button type="button" className="part-focus" onClick={onTimeLine}>
              <time dateTime={last.on}>{onText(last.on, now)}</time>
              <Spelled text={withDates(last.text, now)} />
            </button>
          </dd>
        </div>
      )}
      {below.length > 0 && (
        <div>
          <dt>下面的页</dt>
          <dd className="tp-links"><PageLinks pages={below} onOpen={onOpenTopic} /></dd>
        </div>
      )}
    </dl>
  );
}
