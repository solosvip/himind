// 主干、分支、下级分支那一页：下面每一层一组。线和叶子画在画布上；组名、每一行是按钮，叠在上面。
// 名单多长都行：只画看得见的那一截，滚到哪画到哪。
import { useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type MouseEvent } from 'react';
import { useBarSeat } from '../../assistant';
import type { KnowledgeBranch, Ref } from '../../bridge';
import { Icon } from '../../icons';
import { navBeforeChange } from '../../nav';
import { Words } from '../../parts';
import { fitCanvas, paint, type Scene } from '../../strands';
import { showWalkPage } from '../../walk';
import { layLimb, type LimbName, type LimbRow } from './limb';
import { limbPicture } from './picture';
import type { Target } from './plan';
import { at, inks, sinceOf, useMeasure, useSize } from './view';
import './limb.css';

/** 画布一截一截地切：每截多高 */
const TILE = 640;
/** 每一页滚到哪了：回到这一页时还在原处 */
const scrolled = new Map<string, number>();

interface LimbViewProps {
  page: KnowledgeBranch;
  now: string;
  onOpen(target: Target): void;
  /** 在一处的名字上点右键 */
  onMenu(node: Ref, event: MouseEvent<HTMLElement>): void;
}

type LimbTopic = NonNullable<LimbRow['topic']>;
type Acts = Pick<LimbViewProps, 'onOpen' | 'onMenu'>;

function Tile({ scene, index, width, height }: { scene: Scene; index: number; width: number; height: number }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useLayoutEffect(() => {
    const ctx = fitCanvas(ref.current!, width, height);
    const top = index * TILE;
    ctx.translate(0, -top);
    paint(ctx, scene, { top, bottom: top + height });
  }, [scene, index, width, height]);
  return <canvas ref={ref} className="kt-tile" style={{ top: index * TILE, width, height }} aria-hidden />;
}

function GroupName({ name: { node, count, left, y }, onOpen, onMenu }: Acts & { name: LimbName }) {
  return (
    <button
      type="button"
      className="kt-group part-focus"
      style={at(left, y)}
      onClick={() => onOpen({ kind: 'node', id: node.id })}
      onContextMenu={(event) => onMenu(node, event)}
    >
      <span data-walk={node.id}>{node.name}</span>
      {count > 5 && <small>{count}</small>}
    </button>
  );
}

/** 归在它下面的几页：一排小名字。放不下的整个不写，键盘也不走到那儿去 */
function Below({ pages, onOpen, onMenu }: Acts & { pages: LimbTopic['below'] }) {
  const ref = useRef<HTMLSpanElement>(null);
  // 每回画完都看一遍：窗口拉宽拉窄，放得下几个跟着变
  useLayoutEffect(() => {
    const all = [...ref.current!.children] as HTMLElement[];
    for (const one of all) one.inert = one.offsetTop > all[0]!.offsetTop;
  });
  return (
    <span className="kt-row-below" ref={ref}>
      {pages.map((one) => (
        <button
          key={one.id}
          type="button"
          className="part-focus"
          onClick={(event) => (event.stopPropagation(), onOpen({ kind: 'topic', id: one.id }))}
          onContextMenu={(event) => (event.stopPropagation(), onMenu(one, event))}
        >
          <span data-walk={one.id}>{one.short ?? one.name}</span>
        </button>
      ))}
    </span>
  );
}

/** 一行一个主题。点整行哪儿都算；键盘停在里面那颗按钮上，按下去也是点在这一行 */
function Row({ row, left, reach, onOpen, onMenu }: Acts & { row: LimbRow; left: number; reach: number }) {
  const style = { top: row.y, left, '--kt-reach': `${reach}px` } as CSSProperties;
  if (row.more) {
    const { node, count } = row.more;
    return (
      <div className="kt-row kt-more" style={style} onClick={() => onOpen({ kind: 'node', id: node.id })}>
        <button type="button" className="kt-row-open part-focus">
          <b>
            还有 {count} 个<Icon name="chevronR" size="sm" />
          </b>
        </button>
      </div>
    );
  }
  const { topic } = row;
  return (
    <div
      className="kt-row"
      data-soft={!topic.written || undefined}
      style={style}
      onClick={() => onOpen({ kind: 'topic', id: topic.id })}
      onContextMenu={(event) => onMenu(topic, event)}
    >
      <button type="button" className="kt-row-open part-focus">
        <span className="kt-row-text">
          <b data-walk={topic.id}>
            <Words text={topic.name} />
          </b>
          {topic.line && <i>{topic.line}</i>}
        </span>
        <span className="kt-row-count">
          {!topic.written && <span>{`${topic.items} 条收藏 · 还没写`}</span>}
          {topic.written && topic.marks.confirmed > 0 && <span>{`已证实 ${topic.marks.confirmed}`}</span>}
          {topic.written && topic.marks.wrong > 0 && <span data-wrong>{`有误 ${topic.marks.wrong}`}</span>}
          {topic.doubts > 0 && <span data-wrong>{`说不准 ${topic.doubts}`}</span>}
        </span>
      </button>
      {topic.below.length > 0 && <Below pages={topic.below} onOpen={onOpen} onMenu={onMenu} />}
    </div>
  );
}

export function LimbView({ page, now, onOpen, onMenu }: LimbViewProps) {
  const [ref, size] = useSize('limb');
  const measure = useMeasure();
  const since = sinceOf(now);
  const limbed = useMemo(() => (size && size.width > 0 ? layLimb(page, size, measure, since) : null), [page, size, measure, since]);
  const scene = useMemo(() => limbed && limbPicture(limbed, inks(), now), [limbed, now]);
  // 底下的框偏左一点：右边是一行行的字
  useBarSeat(limbed && { x: limbed.faceX + 70 });
  const id = page.node.id;
  const [top, setTop] = useState(0);
  const ready = limbed !== null;

  // 换了一处、或排好了第一遍：滚回上次看到的地方。换页前一刻再记一次：滚动事件晚一拍，点得快就没记上
  useLayoutEffect(() => {
    if (!ready) return;
    const box = ref.current!;
    box.scrollTop = scrolled.get(id) ?? 0;
    setTop(Math.floor(box.scrollTop / TILE) * TILE);
    return navBeforeChange(() => scrolled.set(id, box.scrollTop));
  }, [id, ready, ref]);

  // 换页时从这一页走出去、走进来（排在滚回原处之后）
  const root = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const field = root.current?.querySelector('.kt-field');
    if (!field || !scene) return;
    return showWalkPage({ id, root: root.current!, origin: field, scene });
  }, [id, scene]);

  // 看得见的那一截，上下各多画一截
  const from = top - TILE;
  const to = top + TILE + (size?.height ?? 0);
  const tiles = limbed
    ? Array.from({ length: Math.ceil(limbed.height / TILE) }, (_, i) => i).filter((i) => (i + 1) * TILE > from && i * TILE < to)
    : [];
  const names = useMemo(() => new Map(limbed?.names.map((name) => [name.first, name])), [limbed]);
  const [down, setDown] = useState(false);

  return (
    <div className="kt kt-limb" ref={root}>
      <h2
        className="kt-limb-name"
        data-walk={id}
        data-long={page.node.name.length > 6 || undefined}
        onContextMenu={(event) => onMenu(page.node, event)}
      >
        {page.node.name}
      </h2>
      <div
        className="kt-scroll"
        ref={ref}
        data-down={down || undefined}
        style={limbed ? ({ '--kt-face': `${limbed.faceX}px` } as CSSProperties) : undefined}
        onScroll={(event) => {
          const now = event.currentTarget.scrollTop;
          scrolled.set(id, now);
          // 跨过一截才重画一回
          setTop(Math.floor(now / TILE) * TILE);
          setDown(now > 8);
        }}
      >
        {limbed && scene && (
          <div className="kt-field" style={{ width: limbed.width, height: limbed.height }}>
            {tiles.map((i) => (
              <Tile key={i} scene={scene} index={i} width={limbed.width} height={Math.min(TILE, limbed.height - i * TILE)} />
            ))}
            {/* 先后就是按 Tab、读屏的先后：一个组名，接它自己那几行。组名全在，各行只画滚到附近的 */}
            {limbed.rows.flatMap((row) => {
              const name = names.get(row.key);
              return [
                name && <GroupName key={`name ${name.node.id}`} name={name} onOpen={onOpen} onMenu={onMenu} />,
                row.y > from && row.y < to && (
                  <Row
                    key={`row ${row.key}`}
                    row={row}
                    left={limbed.textLeft}
                    reach={limbed.faceX - 40 - limbed.textLeft}
                    onOpen={onOpen}
                    onMenu={onMenu}
                  />
                ),
              ];
            })}
          </div>
        )}
      </div>
      {limbed && limbed.per > 1 && <p className="kt-say">{`一根线 = ${limbed.per} 条收藏`}</p>}
    </div>
  );
}
