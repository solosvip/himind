// 知识树那一页：整个知识库一棵树。线、叶子、点画在画布上；能点能停的名字是按钮，叠在上面。
// 停在一根茎上出一张小卡，它的线亮起来、别的退下去；指针点在哪片叶子上就走进哪一片。
import { useEffect, useLayoutEffect, useMemo, useRef, type CSSProperties, type KeyboardEvent, type MouseEvent, type ReactNode } from 'react';
import type { KnowledgeTree, Ref } from '../../bridge';
import { fitCanvas, paint } from '../../strands';
import { showWalkPage } from '../../walk';
import { Intro, Legend } from './Around';
import type { Stem } from './arrange';
import { useAskUnder } from './askPlace';
import { dateLabels } from './dates';
import { growNamed } from './growNamed';
import { grownTree } from './kept';
import { LeafCard } from './LeafCard';
import { litScene, spotsFor, type Spot } from './lit';
import { leafAt } from './peek';
import { pictureOf } from './picture';
import type { Target } from './plan';
import { playFrom } from './play';
import { paintRecent, pickLines, recentScene } from './recentLight';
import { seatOf } from './seat';
import { stemLabel } from './stemLabel';
import { tipsOf } from './tips';
import type { Chains } from './titles';
import { useHover } from './useHover';
import { at, inks, sinceOf, useMeasure, useSize } from './view';
import './knowledgeTree.css';

/** 最近更新点中的那一回；在知识库里找到的那几个主题也用它 */
export interface RecentFocus {
  id: string;
  /** 动到的几处，每处一串号：从主题往大里数 */
  lit: Chains;
  /** 每一处的叶子上放一个看不见的记号（data-tip 写这个号，顺序照 lit），右边那一栏往那里引线 */
  tips?: readonly string[] | undefined;
  /** 这一屏几回各动到哪几处：名字一次留好位置 */
  all: readonly Chains[];
  /** 哪天收进来的那条；自己改的那种没有 */
  day?: string | undefined;
}

export interface KnowledgeTreeViewProps {
  tree: KnowledgeTree;
  now: string;
  onOpen(target: Target): void;
  /** 在一处的名字、叶子上点右键 */
  onMenu?(node: Ref, event: MouseEvent<HTMLElement>): void;
  /** 小卡里一个主题那几行（一句话、最近三条收藏）：内容归主题页那边，谁用谁给 */
  topicPeek(id: string): ReactNode;
  /**
   * 最近更新：只亮那一条收藏自己的线、只写亮着的名字，别的退得很淡；四周的说明不出，底下的框由页面放（askPlace.ts）。
   * 它在土里的那一点上放一个看不见的记号（data-seat），最近更新的那根线落到那里
   */
  recent?: RecentFocus | undefined;
  /** 停在右边哪一组上（recent.tips 里的号）：别处亮着的叶子退淡。不放进 recent：换它不用重新排树 */
  only?: string | undefined;
}

/** 卡的底边离底下的框至少多远 */
const ABOVE_STONE = 20;
const NONE: ReadonlySet<string> = new Set();

/** 指针在树那一张纸上的哪儿 */
function spotOf(event: MouseEvent<HTMLButtonElement>): [number, number] {
  const field = event.currentTarget.parentElement!.getBoundingClientRect();
  return [event.clientX - field.left, event.clientY - field.top];
}

export function KnowledgeTreeView({ tree, now, onOpen, onMenu, topicPeek, recent, only }: KnowledgeTreeViewProps) {
  const [ref, size] = useSize(recent ? undefined : 'tree');
  useAskUnder(recent ? null : size);
  const canvas = useRef<HTMLCanvasElement>(null);
  const measure = useMeasure();
  const since = sinceOf(now);
  const grown = useMemo(() => {
    if (!size || size.width <= 0) return null;
    return recent ? growNamed(tree, size, measure, since, { now: recent.lit, all: recent.all }) : grownTree(tree, size, measure, since);
  }, [tree, size, measure, since, recent]);
  const { shown, point, leave, stay, hush } = useHover<Spot & { key: string }>();
  const scene = useMemo(() => grown && pictureOf(grown, inks(), now), [grown, now]);
  const hot = shown ? grown?.stems.find((stem) => stem.key === shown.stem) : undefined;
  const spots = useMemo(() => (grown && recent ? spotsFor(grown, recent.lit) : []), [grown, recent]);
  const picked = useMemo(() => (grown && recent ? pickLines(grown, spots, recent.day, recent.id) : null), [grown, spots, recent]);
  const lights = useMemo(() => (scene && picked ? recentScene(scene, picked, inks()) : null), [scene, picked]);
  const seat = grown && picked && recent?.day ? seatOf(grown.soil, picked.dots, recent.day) : null;
  const tips = useMemo(() => (grown && recent?.tips ? tipsOf(grown, recent.lit) : []), [grown, recent]);
  /** 停在一组上时，亮着的叶子里不归它的那几片 */
  const faded = useMemo(() => {
    const i = only === undefined ? -1 : (recent?.tips?.indexOf(only) ?? -1);
    if (!grown || !recent || !picked || !tips[i]) return NONE;
    const own = pickLines(grown, spotsFor(grown, [recent.lit[i]!]), recent.day, recent.id).leaves;
    return new Set([...picked.leaves].filter((key) => !own.has(key)));
  }, [grown, recent, picked, tips, only]);
  const litTrunks = new Set(spots.flatMap((spot) => grown?.stems.find((stem) => stem.key === spot.stem)?.trunk ?? []));
  /** 这一回是什么时候点中的：那一幕从这时候起放。找到的换了一批（tips）：换之前就亮着的几片接着亮，不再亮一遍 */
  const started = useRef({ id: '', at: 0, lit: NONE, kept: NONE });
  useLayoutEffect(() => {
    if (!recent || !picked) return;
    const { id, at, lit, kept } = started.current;
    const same = id === recent.id;
    started.current = { id: recent.id, at: same ? at : performance.now(), lit: picked.leaves, kept: same ? kept : recent.tips ? lit : NONE };
  }, [recent, picked]);

  // 窗口一变、数据一换，茎挪了地方：卡收掉
  useEffect(() => hush, [grown, hush]);

  const root = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    if (!grown || !scene) return;
    const seen = shown ? litScene(scene, grown, shown, inks().silk[2]) : (lights?.whole ?? scene);
    const surface = canvas.current!;
    const pen = fitCanvas(surface, grown.width, grown.height);
    let stop: (() => void) | undefined;
    if (lights && !shown) {
      stop = playFrom(started.current.at, (t) => {
        surface.toggleAttribute('data-playing', t < 1);
        pen.clearRect(0, 0, grown.width, grown.height);
        paintRecent(pen, lights, t, started.current.kept, faded);
      });
    } else {
      surface.removeAttribute('data-playing');
      paint(pen, seen);
    }
    const leave = showWalkPage({
      id: '',
      root: root.current!,
      origin: canvas.current!,
      scene: seen,
      spot: (id) => {
        const stem = grown.stems.find((one) => one.target.id === id || one.leaves.some((leaf) => leaf.target.id === id));
        return stem ? [stem.x, stem.y - stem.tall / 2] : null;
      },
    });
    return () => {
      stop?.();
      leave();
    };
    // 窗口拖到另一块屏幕上，树没变、精细程度变了：size 换了一份，照样重画
  }, [grown, scene, shown, lights, faded, size]);

  const spot = (stem: Stem, leaf: string | null) => ({ key: `${stem.key}~${leaf ?? ''}`, stem: stem.key, leaf });
  /** 指针点在叶子上进那一片；点在名字上、或用键盘按的，进这根茎代表的那一处 */
  const enter = (stem: Stem, event: MouseEvent<HTMLButtonElement>) => {
    const leaf = event.detail ? leafAt(stem, ...spotOf(event)) : null;
    const only = stem.leaves.length === 1 ? stem.leaves[0]! : null;
    onOpen(leaf?.target ?? only?.target ?? stem.target);
  };
  /** 右键点在叶子上是那一片，点在名字上是名字写的那一处（写着「其他」的那一枝，指的是主干） */
  const menu = onMenu && ((stem: Stem, event: MouseEvent<HTMLButtonElement>) => {
    const one = leafAt(stem, ...spotOf(event)) ?? stem;
    const { id } = one.target;
    hush();
    onMenu({ id, name: grown!.plan.trunks.find((trunk) => trunk.id === id)?.name ?? one.name }, event);
  });
  const escape = (event: KeyboardEvent) => event.key === 'Escape' && hush();
  const box = ref.current;

  return (
    <div className="kt" ref={root}>
      {!recent && grown && grown.around.intro !== 'none' && (
        <Intro tree={tree} now={now} since={since} short={grown.around.intro === 'line'} onOpen={onOpen} />
      )}
      <div className="kt-scroll" ref={ref}>
        {grown && (
          <div className="kt-field" data-hot={hot ? '' : undefined} style={{ width: grown.width, height: grown.height }} onKeyDown={escape}>
            <canvas className="kt-canvas" ref={canvas} aria-hidden />
            {grown.stems.map((stem) => (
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
                aria-label={stemLabel(stem)}
                onClick={(event) => enter(stem, event)}
                onContextMenu={menu && ((event) => menu(stem, event))}
                onPointerMove={(event) => point(spot(stem, leafAt(stem, ...spotOf(event))?.key ?? null))}
                onPointerLeave={leave}
                onFocus={(event) => event.currentTarget.matches(':focus-visible') && point(spot(stem, null))}
                onBlur={leave}
              >
                {stem.says}
              </button>
            ))}
            {grown.trunkNames.map(({ trunk, name, x, top, bottom, lift, cut }) => {
              const node = grown.plan.trunks[trunk]!;
              // 写在一枝顶上的就是那一枝的名字：停在上面一样出小卡
              const own = lift === undefined ? undefined : grown.stems.find((stem) => stem.trunk === trunk);
              return (
                <button
                  key={trunk}
                  type="button"
                  className="kt-trunk part-focus"
                  data-walk={node.id}
                  data-crown={own && ''}
                  data-hot={hot?.trunk === trunk || undefined}
                  data-dim={(recent && !litTrunks.has(trunk)) || undefined}
                  style={{
                    ...at(x, bottom + (lift ?? 0)), fontSize: grown.trunkSize, '--kt-lift': `${lift ?? 0}px`, ...(cut && { maxHeight: bottom - top }),
                  } as CSSProperties}
                  onClick={() => onOpen({ kind: 'node', id: node.id })}
                  onContextMenu={onMenu && ((event) => onMenu(node, event))}
                  onPointerMove={own && (() => point(spot(own, null)))}
                  onPointerLeave={own && leave}
                >
                  {name}
                </button>
              );
            })}
            {dateLabels(grown.soil, tree.river.grain, recent && { day: recent.day }).map((label) => (
              <span
                key={label.heap}
                className="kt-date"
                data-fresh={(label.lit === undefined && label.fresh) || undefined}
                data-lit={label.lit || undefined}
                data-dim={label.lit === false || undefined}
                style={at(label.x, label.y)}
              >
                {label.text}
              </span>
            ))}
            {seat && <span className="kt-seat" data-seat="" style={at(seat.x, seat.y)} aria-hidden />}
            {tips.map((tip, i) => {
              const id = recent!.tips![i];
              return tip && <span key={id} className="kt-seat" data-tip={id} data-stem={tip.stem} style={at(...tip.at)} aria-hidden />;
            })}
            {hot && box && (
              <LeafCard
                key={hot.key}
                stem={hot}
                leaf={hot.leaves.find((leaf) => leaf.key === shown!.leaf) ?? null}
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
      {!recent && grown?.around.legend && <Legend per={grown.plan.per} grain={grown.plan.grain} heaps={tree.river.grain} capped={grown.plan.capped} />}
    </div>
  );
}
