// 题目下面那一排：一句一片叶子，照标记一组一组长在细枝上，有多可信一眼看得出来；点哪一片去到页上那一句。
// 叶子只给鼠标点，键盘、读屏走正文里的那几片：这里只念下面写的几句。看一条收藏原文的那一页也用它。
import type { CSSProperties } from 'react';
import type { Standing, Topic } from '../../bridge';
import { textWidth } from '../../tweet';
import { ClaimMarkIcon, MARK_TIPS, MARKS, STANDING_WORDS } from './ClaimMark';
import { leafRoom } from './leafRoom';
import { oneSource, type TopicPlan } from './plan';
import { lookOf, type Fresh } from './steps/steps';

const LONE = '仅一处来源', EDITED = '已编辑';

interface SprigsProps {
  /** 一组一枝；没有叶子的那组不画 */
  groups: readonly { mark: Standing; leaves: readonly { id: string; text: string }[] }[];
  /** 一步步看时，这一步动到了哪几句 */
  fresh?: ReadonlyMap<string, Fresh> | null;
  /** 最右边那几个字；red 是要当心的 */
  tail: readonly { text: string; red?: boolean }[];
  picked: string | null;
  onGo(id: string): void;
}

export function Sprigs({ groups, fresh = null, tail, picked, onGo }: SprigsProps) {
  const grown = groups.filter((one) => one.leaves.length > 0);
  if (!grown.length && !tail.length) return null;
  const sprigs = grown.map(({ mark, leaves }) => ({ many: leaves.length, label: textWidth(`${STANDING_WORDS[mark]} ${leaves.length}`) }));
  // 最右边那几个字、每两枝之间的空，先留出来
  const taken = `${grown.length - 1 + tail.length} * var(--sp-16) - ${textWidth(tail.map((one) => one.text).join(''))}em`;
  return (
    <div className="tp-twig" style={grown.length ? ({ '--room': leafRoom(sprigs, taken) } as CSSProperties) : undefined}>
      {grown.map(({ mark, leaves }) => (
        <div key={mark} data-mark={mark}>
          <p aria-hidden="true">
            {leaves.map(({ id, text }) => (
              <button
                key={id}
                type="button"
                tabIndex={-1}
                data-on={id === picked || undefined}
                data-fresh={lookOf([id], fresh)}
                title={text}
                onClick={() => onGo(id)}
              >
                <ClaimMarkIcon mark={mark} />
              </button>
            ))}
          </p>
          <span title={MARK_TIPS[mark]}>
            {STANDING_WORDS[mark]} <b>{leaves.length}</b>
          </span>
        </div>
      ))}
      {tail.length > 0 && (
        <em>
          {tail.map(({ text, red }) => (
            <span key={text} className={red ? 'tp-lone' : undefined}>
              {text}
            </span>
          ))}
        </em>
      )}
    </div>
  );
}

interface TwigProps {
  topic: Topic;
  plan: TopicPlan;
  fresh: ReadonlyMap<string, Fresh> | null;
  picked: string | null;
  onGo(claim: string): void;
}

/** 主题页的：树上的五种标记，「仅一处来源」「已编辑」写在最右边 */
export function Twig({ topic, plan, fresh, picked, onGo }: TwigProps) {
  const claims = plan.order.map((id) => plan.byId.get(id)!);
  if (!claims.length && !topic.editedFields.length) return null;
  const groups = MARKS.map((mark) => ({ mark, leaves: claims.filter((claim) => claim.mark === mark) }));
  const tail = [...(oneSource(topic) ? [{ text: LONE, red: true }] : []), ...(topic.editedFields.length ? [{ text: EDITED }] : [])];
  return <Sprigs {...{ groups, fresh, tail, picked, onGo }} />;
}
