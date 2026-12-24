// 知识树那一页：整个知识库一棵树。线、叶子、点画在画布上；能点能停的名字是按钮，叠在上面。
// 停在一根茎上出一张小卡，它的线亮起来、别的退下去；指针点在哪片叶子上就走进哪一片。
import { useEffect, useLayoutEffect, useMemo, useRef, type CSSProperties, type KeyboardEvent, type MouseEvent, type ReactNode } from 'react';
import type { KnowledgeTree } from '../../bridge';
import { fitCanvas, paint } from '../../strands';
import { showWalkPage } from '../../walk';
import { AskBox, Intro, Legend } from './Around';
import type { Stem } from './arrange';
import { dateLabels } from './dates';
import { growTree } from './grow';
import { LeafCard } from './LeafCard';
import { litScene, litSpots, spotsFor, type Spot } from './lit';
import { leafAt } from './peek';
import { pictureOf } from './picture';
import type { Target } from './plan';
import { useHover } from './useHover';
import { seatOf } from './seat';
import { at, inks, sinceOf, useMeasure, useSize } from './view';
import './knowledgeTree.css';

export interface KnowledgeTreeViewProps {
  tree: KnowledgeTree;
  now: string;
  onOpen(target: Target): void;
  /** 小卡里一个主题那几行（一句话、最近三条收藏）：内容归主题页那边，谁用谁给 */
  topicPeek(id: string): ReactNode;
  /** 只点亮这几处、别的退下去（最近更新）：每处一串号，从主题往大里数。给了它，四周的说明不出 */
  lit?: readonly (readonly string[])[];
  /** 和 lit 一起给：哪天收进来的那条。它在土里的那一点上放一个看不见的记号（data-seat），最近更新的那根线落到那里 */
  day?: string;
}

/** 卡的底边离提问的框至少多远 */
const ABOVE_STONE = 20;

/** 指针在树那一张纸上的哪儿 */
function spotOf(event: MouseEvent<HTMLButtonElement>): [number, number] {
  const field = event.currentTarget.parentElement!.getBoundingClientRect();
  return [event.clientX - field.left, event.clientY - field.top];
}

export function KnowledgeTreeView({ tree, now, onOpen, topicPeek, lit, day }: KnowledgeTreeViewProps) {
  const [ref, size] = useSize();
  const canvas = useRef<HTMLCanvasElement>(null);
  const measure = useMeasure();
  const since = sinceOf(now);
  const grown = useMemo(() => (size && size.width > 0 ? growTree(tree, size, measure, since) : null), [tree, size, measure, since]);
  const { shown, point, leave, stay, hush } = useHover<Spot & { key: string }>();
  const scene = useMemo(() => grown && pictureOf(grown, inks(), now), [grown, now]);
  const hot = shown ? grown?.stems.find((stem) => stem.key === shown.stem) : undefined;
  const seat = useMemo(() => (grown && lit && day ? seatOf(grown, spotsFor(grown, lit), day) : null), [grown, lit, day]);

  // 窗口一变、数据一换，茎挪了地方：卡收掉
  useEffect(() => hush, [grown, hush]);

  const root = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    if (!grown || !scene) return;
    const bright = inks().silk[2];
    const rest = lit ? litSpots(scene, grown, spotsFor(grown, lit), bright) : scene;
    const seen = shown ? litScene(scene, grown, shown, bright) : rest;
    paint(fitCanvas(canvas.current!, grown.width, grown.height), seen);
    return showWalkPage({
      id: '',
      root: root.current!,
      origin: canvas.current!,
      scene: seen,
      spot: (id) => {
        const stem = grown.stems.find((one) => one.target.id === id || one.leaves.some((leaf) => leaf.target.id === id));
        return stem ? [stem.x, stem.y - stem.tall / 2] : null;
      },
    });
  }, [grown, scene, shown, lit]);

  const spot = (stem: Stem, leaf: string | null) => ({ key: `${stem.key}~${leaf ?? ''}`, stem: stem.key, leaf });
  /** 指针点在叶子上进那一片；点在名字上、或用键盘按的，进这根茎代表的那一处 */
  const enter = (stem: Stem, event: MouseEvent<HTMLButtonElement>) => {
    const leaf = event.detail ? leafAt(stem, ...spotOf(event)) : null;
    const only = stem.leaves.length === 1 ? stem.leaves[0]! : null;
    onOpen(leaf?.target ?? only?.target ?? stem.target);
  };
  const escape = (event: KeyboardEvent) => event.key === 'Escape' && hush();
  const box = ref.current;

  return (
    <div className="kt" ref={root}>
      <div className="kt-scroll" ref={ref}>
        {grown && (
          <div className="kt-field" data-hot={hot ? '' : undefined} style={{ width: grown.width, height: grown.height }} onKeyDown={escape}>
            <canvas className="kt-canvas" ref={canvas} aria-hidden />
            {grown.stems.map((stem) => {
              const only = stem.leaves.length === 1 ? stem.leaves[0]! : null;
              return (
                <button
                  key={stem.key}
                  type="button"
                  className="kt-name part-focus"
                  data-walk={stem.target.id}
                  data-hot={hot === stem || undefined}
                  style={{
                    ...at(stem.x, stem.nameY),
                    fontSize: grown.nameSize,
                    '--kt-w': `${stem.radius * 2 + 6}px`,
                    '--kt-h': `${stem.y - stem.nameY}px`,
                  } as CSSProperties}
                  aria-label={only ? only.name : stem.name}
                  onClick={(event) => enter(stem, event)}
                  onPointerMove={(event) => point(spot(stem, leafAt(stem, ...spotOf(event))?.key ?? null))}
                  onPointerLeave={leave}
                  onFocus={(event) => event.currentTarget.matches(':focus-visible') && point(spot(stem, null))}
                  onBlur={leave}
                >
                  {stem.says}
                </button>
              );
            })}
            {grown.trunkNames.map((trunk) => (
              <button
                key={trunk.trunk}
                type="button"
                className="kt-trunk part-focus"
                data-walk={grown.plan.trunks[trunk.trunk]!.id}
                data-hot={hot?.trunk === trunk.trunk || undefined}
                style={{ ...at(trunk.x, trunk.bottom), fontSize: grown.trunkSize }}
                onClick={() => onOpen({ kind: 'node', id: grown.plan.trunks[trunk.trunk]!.id })}
              >
                {trunk.name}
              </button>
            ))}
            {dateLabels(grown.soil, tree.river.grain).map((label) => (
              <span key={label.heap} className="kt-date" data-fresh={label.fresh || undefined} style={at(label.x, label.y)}>
                {label.text}
              </span>
            ))}
            {seat && <span className="kt-seat" data-seat="" style={at(seat.x, seat.y)} aria-hidden />}
            <AskBox cx={grown.cx} stone={grown.stone} />
            {hot && box && (
              <LeafCard
                key={hot.key}
                stem={hot}
                leaf={hot.leaves.find((leaf) => leaf.key === shown!.leaf) ?? null}
                grain={grown.plan.grain}
                tree={tree}
                now={now}
                field={{ from: box.scrollLeft, to: box.scrollLeft + box.clientWidth, bottom: grown.stone.top - ABOVE_STONE }}
                topicPeek={topicPeek}
                onOpen={onOpen}
                onEnter={stay}
                onLeave={leave}
              />
            )}
          </div>
        )}
      </div>
      {!lit && grown && grown.around.intro !== 'none' && (
        <Intro tree={tree} now={now} since={since} short={grown.around.intro === 'line'} onOpen={onOpen} />
      )}
      {!lit && grown?.around.legend && <Legend per={grown.plan.per} grain={grown.plan.grain} heaps={tree.river.grain} capped={grown.plan.capped} />}
    </div>
  );
}
