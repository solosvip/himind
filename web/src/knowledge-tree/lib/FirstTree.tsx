// 知识树还一个主题都没有时那一页（知识库第 08 张）：骨架和长大以后一样——左上角说明、右上角图例、中间的树、底下的框、土里的日期，
// 只是土里排的是整个收藏，中间是一棵还没有内容的小树苗（sapling.ts），底下的框写现在该做的一件（firstSteps.ts）。
import { useLayoutEffect, useMemo, useRef, type CSSProperties } from 'react';
import type { KnowledgeTree } from '../../bridge';
import { StatusDot } from '../../parts';
import { fitCanvas, LeafMark } from '../../strands';
import { useBarSeat } from '../../assistant';
import { dateLabels } from './dates';
import type { FirstGo, FirstNext, FirstWords } from './firstSteps';
import { stoneOf, type Stone } from './grow';
import { playFrom } from './play';
import { SAPLING_LOWEST, saplingOf } from './sapling';
import { paintSapling } from './saplingPaint';
import { at, inks, useSize } from './view';
import './knowledgeTree.css';
import './firstTree.css';

/** 框底下写着发给谁：日期离框的边太近就不写，不然像接着念的一句 */
const BESIDE = 36;

/** 右边那颗圆：圆心离框的边多远，圆多高 */
const BESIDE_NEXT = 34;
const BAR = 44;

/** 这一回开窗口，树苗长过一遍了没有：再走进来直接是长好的 */
let grownAt = 0;

export interface FirstTreeProps {
  tree: KnowledgeTree;
  words: FirstWords;
  onGo(where: FirstGo): void;
}

export function FirstTree({ tree, words, onGo }: FirstTreeProps) {
  const [ref, size] = useSize();
  const canvas = useRef<HTMLCanvasElement>(null);
  const { heaps, grain } = tree.river;
  const grown = useMemo(() => size && size.width > 0 && saplingOf(size, heaps), [size, heaps]);
  useLayoutEffect(() => {
    if (!grown) return;
    const surface = canvas.current!;
    const pen = fitCanvas(surface, grown.width, grown.height);
    grownAt ||= performance.now();
    return playFrom(grownAt, (t) => {
      pen.clearRect(0, 0, grown.width, grown.height);
      paintSapling(pen, grown, inks(), t);
      surface.toggleAttribute('data-playing', t < 1);
    });
  }, [grown]);

  // 框钉在窗口里（和长大以后一样），窗口矮了也看得见；别的都跟着树一起滚，字就压不到叶子上
  const { cx, stone } = stoneOf(size ?? { width: 0, height: 0 }, SAPLING_LOWEST, true);
  // 搜索的框让开它，收成右边一颗圆
  useBarSeat(size && { x: cx + stone.half + BESIDE_NEXT, bottom: size.height - stone.top - (stone.height + BAR) / 2, round: cx });
  return (
    <div className="kt kt-first">
      <div className="kt-scroll" ref={ref}>
        {grown && (
          <div className="kt-field" style={{ width: grown.width, height: grown.height }}>
            <canvas className="kt-canvas" ref={canvas} aria-hidden />
            {grown.soil.tufts.length > 0 &&
              dateLabels(grown.soil, grain).filter((label) => Math.abs(label.x - grown.cx) > grown.stone.half + BESIDE).map((label) => (
                <span key={label.heap} className="kt-date" style={at(label.x, label.y)}>
                  {label.text}
                </span>
              ))}
            <Steps words={words} onGo={onGo} />
            <ul className="kt-legend" aria-label="图例">
              <li>
                {`一根线 = ${grown.per > 1 ? ` ${grown.per} ` : '一'}条收藏`}
                <Thread />
              </li>
              <li>
                一片叶子 = 一个主题
                <LeafMark className="kt-leaf kt-leaf-empty" />
              </li>
              {heaps.some((heap) => heap.items > heap.loose) && (
                <li>
                  已拆解
                  <Thread fresh />
                </li>
              )}
            </ul>
            <div className="kt-sends" style={{ ...across(grown.cx, grown.stone), top: grown.stone.top + grown.stone.height }}>
              {words.sends.map((line) => (
                <p key={line}>{line}</p>
              ))}
            </div>
          </div>
        )}
      </div>
      {grown && <Next next={words.next} style={{ ...across(cx, stone), top: stone.top, height: stone.height }} onGo={onGo} />}
    </div>
  );
}

/** 底下那个框从左到右占到哪 */
const across = (cx: number, { half }: Stone) => ({ left: cx - half, width: half * 2 });

const Thread = ({ fresh }: { fresh?: boolean }) => (
  <svg viewBox="0 0 22 12" aria-hidden>
    <path className="kt-thread" data-fresh={fresh} d="M1 9C7 9 9 3 21 3" />
  </svg>
);

function Steps({ words, onGo }: { words: FirstWords; onGo(where: FirstGo): void }) {
  return (
    <div className="kt-intro">
      <p>和助手一起，把讲同一件事的收藏整理成一页，每句都能回到原文，以后要用时直接翻出来。</p>
      <h2>如何开始</h2>
      <ol>
        {words.steps.map((step, i) => (
          <li key={step.name} data-done={step.done || undefined} aria-current={i === words.at ? 'step' : undefined}>
            <button type="button" className="part-focus" onClick={() => onGo(step.go)}>
              <LeafMark className={step.done ? 'kt-leaf' : 'kt-leaf kt-leaf-empty'} style={{ '--kt-leaf': 'var(--c-kb-leaf-4)' } as CSSProperties} />
              <span>
                {step.name}
                {step.note && <small>{step.note}</small>}
              </span>
            </button>
          </li>
        ))}
      </ol>
    </div>
  );
}

function Next({ next, style, onGo }: { next: FirstNext; style: CSSProperties; onGo(where: FirstGo): void }) {
  return (
    <div className="kt-next" style={style} aria-live="polite">
      {next.state && <StatusDot state={next.state} />}
      <span>{next.text}</span>
      <button type="button" className="part-focus" onClick={() => onGo(next.go)}>
        {next.button}
      </button>
    </div>
  );
}
