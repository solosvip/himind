// 树四周的几样：左上角一共多少、最近更新了哪几个主题；右上角这张图怎么看；树底下提问的框。
import type { CSSProperties } from 'react';
import type { KnowledgeTree, River } from '../../bridge';
import { Icon } from '../../icons';
import { leafPath } from '../../strands';
import type { Stone } from './grow';
import { leafTier } from './picture';
import type { Grain, Target } from './plan';

/** 图例和小卡里的小叶子：四档绿里的第几档 */
export function Leaflet({ tier }: { tier: number }) {
  return (
    <svg className="kt-leaf" viewBox="-8 -14 16 16" aria-hidden style={{ '--kt-leaf': `var(--c-kb-leaf-${tier + 1})` } as CSSProperties}>
      <path d={leafPath(12)} />
    </svg>
  );
}

const DOTS = [[6, 4], [11, 4], [16, 4], [8.5, 9], [13.5, 9]] as const;

const PER_LEAF: Record<Grain, string> = { facet: '主题的一个方面', topic: '一个主题', twig: '一个下级分支', branch: '一个分支' };
const PER_HEAP: Record<River['grain'], string> = { week: '一周', month: '一个月', quarter: '一季', half: '半年', year: '一年' };

interface IntroProps {
  tree: KnowledgeTree;
  now: string;
  /** 从什么时候起算「最近更新」 */
  since: string;
  /** 树上的名字排得高，只留第一行 */
  short: boolean;
  onOpen(target: Target): void;
}

export function Intro({ tree, now, since, short, onOpen }: IntroProps) {
  const { items, topics, written } = tree.totals;
  const today = Date.parse(now);
  return (
    <div className="kt-intro">
      <p>
        <b>{items}</b> 条收藏 · <b>{topics}</b> 个主题 · 已写好 <b>{written}</b> 个
      </p>
      {!short && tree.recent.length > 0 && (
        <>
          <h2>最近更新</h2>
          <ol>
            {tree.recent.slice(0, 4).map((topic) => {
              const day = new Date(topic.updatedAt);
              return (
                <li key={topic.id}>
                  <button type="button" className="part-focus" onClick={() => onOpen({ kind: 'topic', id: topic.id })}>
                    <Leaflet tier={leafTier({ fresh: topic.updatedAt >= since, updatedAt: topic.updatedAt }, today)} />
                    <span>
                      {topic.name}
                      <small>{`${day.getMonth() + 1}.${day.getDate()}`}</small>
                    </span>
                  </button>
                </li>
              );
            })}
          </ol>
        </>
      )}
    </div>
  );
}

interface LegendProps {
  per: number;
  grain: Grain;
  heaps: River['grain'];
  /** 最近更新的太多，只亮了更新最多的那些 */
  capped: boolean;
}

export function Legend({ per, grain, heaps, capped }: LegendProps) {
  return (
    <ul className="kt-legend" aria-label="图例">
      <li>
        {`一根线 = ${per === 1 ? '一' : ` ${per} `}条收藏`}
        <svg viewBox="0 0 22 12" aria-hidden>
          <path className="kt-thread" d="M1 9C7 9 9 3 21 3" />
        </svg>
      </li>
      <li>
        {`一片叶子 = ${PER_LEAF[grain]}`}
        <Leaflet tier={0} />
      </li>
      <li>
        {capped ? '近三天更新最多' : '最近更新'}
        <Leaflet tier={3} />
      </li>
      <li>
        {`一组点 = ${PER_HEAP[heaps]}的收藏`}
        <svg viewBox="0 0 22 12" aria-hidden>
          {DOTS.map(([x, y]) => (
            <circle key={`${x}-${y}`} className="kt-dot" cx={x} cy={y} r={1.7} />
          ))}
        </svg>
      </li>
      <li>
        未归类
        <svg viewBox="0 0 22 12" aria-hidden>
          <circle className="kt-hollow" cx={11} cy={6} r={2.2} />
        </svg>
      </li>
    </ul>
  );
}

/** 把光标放进提问框（右上角那颗放大镜） */
export const focusAsk = () => document.querySelector<HTMLInputElement>('.kt-ask input')?.focus();

/** 提问的框：树的根从它两边淌下去。接上「找」以前，打字回车什么都不发生（整条线走通以前这一页本来就藏着） */
export function AskBox({ cx, stone, hint = '向知识库提问' }: { cx: number; stone: Stone; hint?: string }) {
  return (
    <form
      className="kt-ask"
      style={{ left: cx - stone.half, top: stone.top, width: stone.half * 2, height: stone.height }}
      onSubmit={(event) => event.preventDefault()}
    >
      <Icon name="search" size="md" />
      <input type="text" aria-label={hint} placeholder={hint} autoComplete="off" spellCheck={false} />
      <button type="submit" className="part-focus" aria-label="提问">
        <Icon name="up" size="sm" />
      </button>
    </form>
  );
}
