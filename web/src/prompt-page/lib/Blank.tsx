// 一条都没有的时候：画成这面墙还空着的样子，位置和以后一样；上面一句说怎么才会有。存进第一条，它就落在第一格。
import type { PromptKind } from '../../bridge';
import { blankText } from './blankText';
import { gridRows } from './gridRows';
import { pictureRows, type Tier } from './pictureRows';
import { gridSpace, px } from './sizes';
import { noteRows } from './textRows';
import { noteHeights, noteSpace } from './TextWall';
import './blank.css';

/** 空画框的宽高比：照平时存下来的图常见的那几种 */
const FRAMES = [1, 2 / 3, 16 / 9, 3 / 2, 3 / 4, 16 / 9, 1, 3 / 2, 2 / 3, 16 / 9, 4 / 5, 3 / 2];
/** 视频、前端：空着几格 */
const CELLS = 12;
/** 文字：每一格题目多宽，下面几行字各多宽 */
const NOTES = [
  [46, 98, 94, 100, 96, 92, 60], [58, 96, 100, 92, 98, 54], [40, 100, 95, 98, 72],
  [52, 97, 93, 64], [44, 99, 91, 48], [60, 95, 40],
  [48, 98, 66], [38, 80], [54, 58],
];

/** manual：没给「自动归类」选模型、或者他关掉了，新收藏里的不会自己认；inSets：有，都收在成套的里头 */
export function Blank({ kind, width, tier, manual, inSets }: { kind: PromptKind; width: number; tier: Tier; manual: boolean; inSets: boolean }) {
  const { title, note } = blankText(kind, manual, inSets);
  return (
    <section className="prompt-blank" data-kind={kind}>
      <h2>{title}</h2>
      <p>{note}</p>
      <div className="prompt-blank-wall" aria-hidden="true">
        {kind === 'image' ? <Frames width={width} tier={tier} /> : kind === 'text' ? <Notes width={width} /> : <Cells width={width} />}
      </div>
    </section>
  );
}

function Frames({ width, tier }: { width: number; tier: Tier }) {
  const gap = px('--prompt-gap');
  return pictureRows(FRAMES, width, tier, gap).map(({ height, boxes }, row) => (
    <div key={row} className="prompt-blank-row" style={{ height, marginBottom: gap }}>
      {boxes.map(({ x, y, w, h }) => <i key={`${x},${y}`} style={{ left: x, top: y, width: w, height: h }} />)}
    </div>
  ));
}

function Cells({ width }: { width: number }) {
  const space = gridSpace();
  return gridRows(CELLS, width, space).map(({ height, boxes }, row) => (
    <div key={row} className="prompt-blank-row" style={{ height, marginBottom: px('--prompt-film-row') }}>
      {boxes.map(({ x, w, h }) => <i key={x} style={{ left: x, top: 0, width: w, height: h - space.foot }} />)}
    </div>
  ));
}

const bar = (width: number, at: number, look?: string) => <u key={at} data-look={look} style={{ width: `${width}%` }} />;

function Notes({ width }: { width: number }) {
  const line = noteHeights(['字'], width)[0]!, notes = NOTES.map((one) => ({ high: (one.length - 1) * line, coming: false, today: false }));
  return noteRows(notes, width, noteSpace(), false).map(({ height, boxes, order }, row) => (
    <div key={row} className="prompt-blank-row" style={{ height, marginBottom: px('--prompt-note-row') }}>
      {boxes.map(({ x, w }, n) => (
        <div key={x} className="prompt-blank-note" style={{ left: x, width: w }}>
          {NOTES[order![n]!]!.map((wide, at) => bar(wide, at, at ? undefined : 'name'))}
        </div>
      ))}
    </div>
  ));
}
