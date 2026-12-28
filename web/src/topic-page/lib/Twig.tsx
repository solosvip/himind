// 题目下面那一排：一句一片叶子，照标记一组一组长在细枝上，有多可信一眼看得出来；点哪一片去到页上那一句。
// 叶子只给鼠标点，键盘、读屏走正文里的那几片：这里只念下面写的几句。
import type { CSSProperties } from 'react';
import type { Topic } from '../../bridge';
import { textWidth } from '../../tweet';
import { ClaimMarkIcon, MARK_TIPS, MARK_WORDS, MARKS } from './ClaimMark';
import { leafRoom } from './leafRoom';
import { oneSource, type TopicPlan } from './plan';

const LONE = '仅一处来源', EDITED = '已编辑';

interface TwigProps {
  topic: Topic;
  plan: TopicPlan;
  picked: string | null;
  onGo(claim: string): void;
}

export function Twig({ topic, plan, picked, onGo }: TwigProps) {
  const claims = plan.order.map((id) => plan.byId.get(id)!);
  const groups = MARKS.map((mark) => ({ mark, own: claims.filter((claim) => claim.mark === mark) })).filter((one) => one.own.length > 0);
  const lone = oneSource(topic), edited = topic.editedFields.length > 0;
  if (!groups.length && !edited) return null;
  const sprigs = groups.map(({ mark, own }) => ({ many: own.length, label: textWidth(`${MARK_WORDS[mark]} ${own.length}`) }));
  // 最右边那几个字、每两枝之间的空，先留出来
  const tail = [lone && LONE, edited && EDITED].filter((one) => one !== false);
  const taken = `${groups.length - 1 + tail.length} * var(--sp-16) - ${textWidth(tail.join(''))}em`;
  return (
    <div className="tp-twig" style={groups.length ? ({ '--room': leafRoom(sprigs, taken) } as CSSProperties) : undefined}>
      {groups.map(({ mark, own }) => (
        <div key={mark} data-mark={mark}>
          <p aria-hidden="true">
            {own.map((claim) => (
              <button key={claim.id} type="button" tabIndex={-1} data-on={claim.id === picked || undefined} title={claim.text} onClick={() => onGo(claim.id)}>
                <ClaimMarkIcon mark={mark} />
              </button>
            ))}
          </p>
          <span title={MARK_TIPS[mark]}>
            {MARK_WORDS[mark]} <b>{own.length}</b>
          </span>
        </div>
      ))}
      {(lone || edited) && (
        <em>
          {lone && <span className="tp-lone">{LONE}</span>}
          {edited && <span>{EDITED}</span>}
        </em>
      )}
    </div>
  );
}
