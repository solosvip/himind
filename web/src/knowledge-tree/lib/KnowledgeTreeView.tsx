// 知识树那一页：整个知识库一棵树。线、叶子、点画在画布上；能点能停的名字是按钮，叠在上面。
import { useLayoutEffect, useMemo, useRef, type CSSProperties } from 'react';
import type { KnowledgeTree } from '../../bridge';
import { fitCanvas, paint } from '../../strands';
import { AskBox, Intro, Legend } from './Around';
import { dateLabels } from './dates';
import { growTree } from './grow';
import { pictureOf } from './picture';
import type { Target } from './plan';
import { at, inks, sinceOf, useMeasure, useSize } from './view';
import './knowledgeTree.css';

export interface KnowledgeTreeViewProps {
  tree: KnowledgeTree;
  now: string;
  onOpen(target: Target): void;
}

export function KnowledgeTreeView({ tree, now, onOpen }: KnowledgeTreeViewProps) {
  const [ref, size] = useSize();
  const canvas = useRef<HTMLCanvasElement>(null);
  const measure = useMeasure();
  const since = sinceOf(now);
  const grown = useMemo(() => (size && size.width > 0 ? growTree(tree, size, measure, since) : null), [tree, size, measure, since]);

  useLayoutEffect(() => {
    if (!grown) return;
    paint(fitCanvas(canvas.current!, grown.width, grown.height), pictureOf(grown, inks(), now));
  }, [grown, now]);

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
      {grown && grown.around.intro !== 'none' && (
        <Intro tree={tree} now={now} since={since} short={grown.around.intro === 'line'} onOpen={onOpen} />
      )}
      {grown?.around.legend && <Legend per={grown.plan.per} grain={grown.plan.grain} heaps={tree.river.grain} capped={grown.plan.capped} />}
    </div>
  );
}
