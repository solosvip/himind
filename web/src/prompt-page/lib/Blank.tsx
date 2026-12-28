// 一条都没有的时候：画成这面墙还空着的样子，位置和以后一样；上面一句说怎么才会有。存进第一条，它就落在第一格。
import type { PromptKind } from '../../bridge';
import { BLANK } from './blankText';
import { pictureRows, type Tier } from './pictureRows';
import { px } from './sizes';
import './blank.css';

/** 空画框的宽高比：照平时存下来的图常见的那几种 */
const FRAMES = [1, 2 / 3, 16 / 9, 3 / 2, 3 / 4, 16 / 9, 1, 3 / 2, 2 / 3, 16 / 9, 4 / 5, 3 / 2];
/** 胶片：每条剪成几段、各多长；一行六格、三格的各画三条 */
const STRIPS = [[[1, 1, 1, 1, 1, 1], [2, 1, 3], [1, 2, 1, 2]], [[1, 1, 1], [1, 2], [2, 1]]];
/** 左边一列题目，和右边一行行字，各多宽 */
const NAMES = [52, 66, 44, 60, 50, 40, 56, 48], WORDS = [98, 94, 100, 96, 60];

export function Blank({ kind, width, tier }: { kind: PromptKind; width: number; tier: Tier }) {
  const { title, note } = BLANK[kind];
  return (
    <section className="prompt-blank" data-kind={kind}>
      <h2>{title}</h2>
      <p>{note}</p>
      <div className="prompt-blank-wall" aria-hidden="true">
        {kind === 'image' ? <Frames width={width} tier={tier} /> : kind === 'video' ? <Strips width={width} /> : <Reading />}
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

function Strips({ width }: { width: number }) {
  const wide = width >= 1400, cells = wide ? 6 : 3, height = Math.round((((width + px('--sp-24')) / cells) * 9) / 16);
  return STRIPS[wide ? 0 : 1]!.map((cuts, row) => (
    <div key={row} className="prompt-blank-strip" style={{ height }}>
      {cuts.map((part, index) => <i key={index} style={{ flex: `${part} 0 0` }} />)}
    </div>
  ));
}

const bar = (width: number, at: number, look?: string) => <u key={at} data-look={look} style={{ width: `${width}%` }} />;

function Reading() {
  return (
    <div className="prompt-blank-desk">
      <div>{NAMES.map((width, at) => bar(width, at, at ? undefined : 'strong'))}</div>
      <div>
        {[88, 80].map((width, at) => bar(width, at, 'lead'))}
        <u data-look="meta" />
        <u data-look="pill" />
        {WORDS.map((width, at) => bar(width, at + 2))}
      </div>
    </div>
  );
}
