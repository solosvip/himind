// 知识树那一页：整个知识库一棵树。线、叶子、点画在画布上；能点能停的名字是按钮，叠在上面。
import { useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import type { KnowledgeTree } from '../../bridge';
import { fitCanvas, paint } from '../../strands';
import { AskBox, Intro, Legend } from './Around';
import { dateLabels } from './dates';
import { growTree, type Size } from './grow';
import { inksFrom, pictureOf, type Inks } from './picture';
import type { Target } from './plan';
import './knowledgeTree.css';

/** 最近几天更新的算「最近更新」 */
const RECENT_DAYS = 3;
const DAY = 86400000;

export interface KnowledgeTreeViewProps {
  tree: KnowledgeTree;
  now: string;
  onOpen(target: Target): void;
}

const tokenOf = (name: string) => getComputedStyle(document.documentElement).getPropertyValue(`--${name}`);

/** 量竖写的名字有多长 */
function measurer() {
  const ctx = document.createElement('canvas').getContext('2d')!;
  const family = tokenOf('font-serif');
  return (text: string, size: number, strong: boolean) => {
    ctx.font = `${strong ? 900 : 400} ${size}px ${family}`;
    return ctx.measureText(text).width;
  };
}

function useSize() {
  const ref = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState<Size | null>(null);
  useLayoutEffect(() => {
    const box = ref.current!;
    const look = () => setSize({ width: box.clientWidth, height: box.clientHeight });
    look();
    const watch = new ResizeObserver(look);
    watch.observe(box);
    return () => watch.disconnect();
  }, []);
  return [ref, size] as const;
}

const at = (x: number, y: number): CSSProperties => ({ left: x, top: y });

export function KnowledgeTreeView({ tree, now, onOpen }: KnowledgeTreeViewProps) {
  const [ref, size] = useSize();
  const canvas = useRef<HTMLCanvasElement>(null);
  const inks = useRef<Inks>(null);
  const measure = useMemo(measurer, []);
  const since = new Date(Date.parse(now) - RECENT_DAYS * DAY).toISOString();
  const grown = useMemo(() => (size && size.width > 0 ? growTree(tree, size, measure, since) : null), [tree, size, measure, since]);

  useLayoutEffect(() => {
    if (!grown) return;
    inks.current ??= inksFrom(tokenOf);
    paint(fitCanvas(canvas.current!, grown.width, grown.height), pictureOf(grown, inks.current, now));
  }, [grown, now]);

  const green = new Set(grown?.plan.stems.filter((stem) => stem.leaves.some((leaf) => leaf.fresh)).map((stem) => stem.key));

  return (
    <div className="kt">
      <div className="kt-scroll" ref={ref}>
        {grown && (
          <div className="kt-field" style={{ width: grown.width, height: grown.height }}>
            <canvas className="kt-canvas" ref={canvas} aria-hidden />
            {grown.stems.map((stem) => {
              const only = stem.leaves.length === 1 ? stem.leaves[0]! : null;
              return (
                <button
                  key={stem.key}
                  type="button"
                  className="kt-name part-focus"
                  data-fresh={green.has(stem.key) || undefined}
                  style={{
                    ...at(stem.x, stem.nameY),
                    fontSize: grown.nameSize,
                    '--kt-w': `${stem.radius * 2 + 6}px`,
                    '--kt-h': `${stem.y - stem.nameY}px`,
                  } as CSSProperties}
                  aria-label={only ? only.name : stem.name}
                  onClick={() => onOpen(only ? only.target : stem.target)}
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
            <AskBox cx={grown.cx} stone={grown.stone} />
          </div>
        )}
      </div>
      <Intro tree={tree} now={now} since={since} onOpen={onOpen} />
      {grown && <Legend per={grown.plan.per} grain={grown.plan.grain} heaps={tree.river.grain} capped={grown.plan.capped} />}
    </div>
  );
}
