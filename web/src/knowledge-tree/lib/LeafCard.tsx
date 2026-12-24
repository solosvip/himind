// 停在叶子上出的小卡。一根茎就一处的：名字、它的一句话和最近三条收藏；一根茎上好几片叶子的：上面一张名单，下面是指着的那一处。
import { useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import type { KnowledgeTree } from '../../bridge';
import { Leaflet } from './Around';
import type { Stem, StemLeaf } from './arrange';
import { cardAt, recentTopics, type Field } from './peek';
import { leafTier } from './picture';
import type { Grain, Target } from './plan';
import './leafCard.css';

export const UNIT: Record<Grain, string> = { facet: '个方面', topic: '个主题', twig: '个下级分支', branch: '个分支' };
/** 名单下面那一块按写满来留地方：换着叶子看，名单不会上下跳 */
const FULL = { node: 122, topic: 226 };
/** 一处底下只列最近更新的几个 */
const FEW = 3;

interface LeafCardProps {
  stem: Stem;
  /** 指着的那片叶子；停在名字上是 null */
  leaf: StemLeaf | null;
  grain: Grain;
  tree: KnowledgeTree;
  now: string;
  field: Field;
  /** 一个主题的一句话和最近三条收藏 */
  topicPeek(id: string): ReactNode;
  onOpen(target: Target): void;
  onEnter(): void;
  onLeave(): void;
}

export function LeafCard({ stem, leaf, grain, tree, now, field, topicPeek, onOpen, onEnter, onLeave }: LeafCardProps) {
  const card = useRef<HTMLDivElement>(null);
  const [place, setPlace] = useState<{ left: number; top: number } | null>(null);
  const list = !stem.single && stem.leaves.length > 1;
  const today = Date.parse(now);

  const inside = (target: Target) => {
    if (target.kind === 'topic') return topicPeek(target.id);
    const topics = recentTopics(tree.trunks, target.id);
    if (!topics.length) return null;
    return (
      <>
        <ol className="kt-peek-in">
          {topics.slice(0, FEW).map((topic) => (
            <li key={topic.id}>
              <Leaflet tier={leafTier({ fresh: false, updatedAt: topic.updatedAt }, today)} />
              <span>{topic.name}</span>
            </li>
          ))}
        </ol>
        {topics.length > FEW && <small>还有 {topics.length - FEW} 个</small>}
      </>
    );
  };

  useLayoutEffect(() => {
    const box = card.current!;
    const look = () => {
      const one = box.querySelector<HTMLElement>('.kt-peek-one');
      const full = stem.leaves[0]!.target.kind === 'node' ? FULL.node : FULL.topic;
      const height = one ? box.offsetHeight - one.offsetHeight + full : box.offsetHeight;
      const next = cardAt(stem, { width: box.offsetWidth, height }, field);
      setPlace((old) => (old && old.left === next.left && old.top === next.top ? old : next));
    };
    look();
    // 一句话和收藏是后到的：到了高了，重新放
    const watch = new ResizeObserver(look);
    watch.observe(box);
    return () => watch.disconnect();
  }, [stem, field.from, field.to, field.bottom]);

  useLayoutEffect(() => {
    card.current!.querySelector('li[data-on]')?.scrollIntoView({ block: 'nearest' });
  }, [leaf]);

  const only = stem.leaves.length === 1 ? stem.leaves[0]! : null;
  return (
    <div
      className="kt-peek"
      ref={card}
      data-list={list || undefined}
      // 不高过树那张纸：高出去会冒出滚动条，整棵树重排、卡就没了
      style={{ ...(place ?? { left: 0, top: 0, visibility: 'hidden' }), maxHeight: field.bottom - 8 }}
      onPointerEnter={onEnter}
      onPointerLeave={onLeave}
    >
      {list ? (
        <>
          <h3>
            {stem.name}
            <span>
              {stem.leaves.length} {UNIT[grain]}
            </span>
          </h3>
          <ol className="kt-peek-list">
            {[...stem.leaves].reverse().map((one) => (
              <li key={one.key} data-on={one.key === leaf?.key || undefined}>
                <button type="button" className="part-focus" onClick={() => onOpen(one.target)}>
                  <Leaflet tier={leafTier(one, today)} />
                  <span>{one.name}</span>
                </button>
              </li>
            ))}
          </ol>
          <div className="kt-peek-one">{leaf && inside(leaf.target)}</div>
        </>
      ) : (
        <>
          <h3>{only && !stem.single ? only.name : stem.name}</h3>
          {inside(stem.leaves[0]!.target)}
        </>
      )}
    </div>
  );
}
