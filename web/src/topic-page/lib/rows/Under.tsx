// 题目下面几行：又叫什么；最近一次变化是哪天、变了什么，点了滚到时间线；和助手一起整理过的，是哪天、从哪条收藏开始，点了滚到那回的选择；
// 下面还有哪几页；收藏里又有几条相关的，点了和助手一起补进来。
import { openKeep } from '../../../assistant';
import type { Ref, Topic } from '../../../bridge';
import { dateText } from '../../../shared';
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
  topic: Pick<Topic, 'id' | 'timeline' | 'below' | 'together' | 'more'>;
  now: Date;
  /** 滚到这一节 */
  onHead(key: string): void;
  onOpenTopic(id: string): void;
}

export function Under({ topic: { id, timeline, below, together, more }, now, onHead, onOpenTopic }: UnderProps) {
  const last = timeline[0], begun = together.at(-1);
  if (!last && !begun && !below.length && !more.length) return null;
  return (
    <dl className="tp-facts">
      {last && (
        <div>
          <dt>最近变化</dt>
          <dd>
            <button type="button" className="part-focus" onClick={() => onHead('time')}>
              <time dateTime={last.on}>{onText(last.on, now)}</time>
              <Spelled text={withDates(last.text, now)} />
            </button>
          </dd>
        </div>
      )}
      {begun && (
        <div>
          <dt>一起整理</dt>
          <dd>
            <button type="button" className="tp-one-line part-focus" onClick={() => onHead('together')}>
              <time dateTime={begun.at}>{dateText(new Date(begun.at), now)}</time>
              {`从「${begun.title}」开始`}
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
      {more.length > 0 && (
        <div>
          <dt>相关收藏</dt>
          <dd className="tp-links">
            <span>{`又有 ${more.length} 条，还没写进来`}</span>
            <button type="button" className="part-focus" onClick={() => openKeep(more, id)}>看看</button>
          </dd>
        </div>
      )}
    </dl>
  );
}
