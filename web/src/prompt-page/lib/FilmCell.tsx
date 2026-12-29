// 墙上的一条胶片：长短就是秒数，写了时间段的照段剪开；底下一行是名字。
// 指着画面，那一刻浮出来放大（Loupe）；点它，从那一秒展开。指到名字上，画面往上抬，每一截底下露出写这几秒的那段字，点名字、点字都是复制。
// 没分段的、剪得太碎的，字排成几栏铺满整行。正在搜时只抬起写着它的那几截；写在别处的，接在名字后面。
// 没有画面的（平台没给视频、还没下载到电脑上）：封面后面接着各段的字，一直露着，点哪儿都展开。
import { memo, useEffect, useLayoutEffect, useMemo, useRef, useState, type MouseEvent, type PointerEvent } from 'react';
import type { Prompt } from '../../bridge';
import { Picture } from '../../parts';
import { laidBy, leadIn, type Stretch } from '../../prompts';
import { Beside } from './Beside';
import { Copied, useCopied } from './Copied';
import { filmOf, type Clip, type Film } from './filmClip';
import { findsIn } from './filmFinds';
import { linesOf, partAt, scaleOf, shotsFor, timeIn, type FilmLine, type FilmPart } from './filmRows';
import { fadeWords, fitWords } from './filmWords';
import type { CellProps } from './KindWall';
import { Hits, PromptWords } from './PromptWords';
import { filmSpace, px } from './sizes';
import { sweep } from './sweep';
import './promptWords.css';
import './filmCell.css';

/** 停多久才抬；移开、回到画面上多久落回去 */
const LIFT_MS = 130, LEAVE_MS = 80, BACK_MS = 120;
/** 一截平均不到这么宽，写不下一段字 */
const NARROW = 130;
/** 一截、排成几栏的一行，最多写这么多字：再多也看不见 */
const MOST = 900, PAGE = 2600;
/** 露出搜到的那一处，前面带几个字 */
const LEAD = 24, NOTE_LEAD = 14;

/** 正指着胶片的一处 */
export interface FilmPoint {
  clip: Clip;
  lines: readonly FilmLine[];
  high: number;
  strip: HTMLElement;
  seconds: number;
  /** 鼠标在屏幕上横着的位置 */
  x: number;
}

export interface FilmCellProps extends CellProps {
  /** 整面墙多宽：一秒多宽照它算 */
  wall: number;
  /** 指着画面的一处；没有指着是 null */
  onPoint(at: FilmPoint | null): void;
}

/** 字怎么露：一截写一段；排成几栏铺满整行；没有画面，一直露着 */
type Look = 'beats' | 'page' | 'bare';

function lookOf({ strip }: Film, lines: readonly FilmLine[]): Look {
  if (!strip) return 'bare';
  const count = lines.reduce((sum, one) => sum + one.parts.length, 0), wide = lines.reduce((sum, one) => sum + one.w, 0);
  return lines.some((one) => one.parts.some((part) => part.beat !== null)) && wide / count >= NARROW ? 'beats' : 'page';
}

/** 名字后面那几样；连封面都没有的，字就摆在眼前，不再说一句没有视频 */
function factsOf({ model, references }: Prompt, { clips, main, seconds }: Film, home: string | null): string {
  const clip = clips[main];
  return [
    model, seconds && `${Math.max(1, Math.round(seconds))} 秒`, clips.length > 1 && `${clips.length} 段视频`,
    references !== 0 && (references > 0 ? `参考图 ${references} 张` : '需要参考图'),
    clip && (clip.src ? !clip.here && '视频未下载' : '没有视频'), home,
  ].filter(Boolean).join(' · ');
}

export const FilmCell = memo(function FilmCell({ prompt, home, width, wall, terms, fills, out, busy, onOpen, onCopy, onPoint }: FilmCellProps) {
  const laid = laidBy(prompt), film = filmOf(laid), clip = film.clips[film.main], { cut } = filmSpace(), { high } = scaleOf(wall, filmSpace());
  const lines = useMemo(() => linesOf(film, laid, width, wall, filmSpace()), [film, laid, width, wall]);
  const look = lookOf(film, lines), bare = look === 'bare', finding = terms.length > 0;
  const [up, setUp] = useState(false), [drawn, setDrawn] = useState(false), [said, say] = useCopied();
  const root = useRef<HTMLDivElement>(null), timer = useRef(0), aim = useRef(false);

  const beats = useMemo(() => [...new Set(lines.flatMap((one) => one.parts).filter((one) => one.look !== 'cover').map((one) => one.beat))], [lines]);
  const spanOf = (beat: number | null) => (beat === null ? { at: 0, length: prompt.text.length } : prompt.segments[beat]!);
  // 排成几栏的抬起来才看得见，搜的时候都写在名字后面
  const { inside, note } = useMemo(
    () => findsIn(prompt.text, look === 'page' ? [] : beats.filter((one) => bare || one !== null).map(spanOf), terms), [prompt, look, bare, beats, terms]);
  const hitOf = (beat: number | null) => (look === 'page' ? undefined : inside[beats.filter((one) => bare || one !== null).indexOf(beat)]);

  useLayoutEffect(() => {
    if (bare) fadeWords(root.current!);
    else if (drawn && !finding) fitWords(root.current!, high - px('--prompt-film-slit'));
  }, [bare, drawn, finding, look, high, lines, prompt, fills, terms]);

  const to = (next: boolean, wait: number) => {
    if (aim.current === next) return;
    aim.current = next;
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setUp(next), wait);
  };
  useEffect(() => () => window.clearTimeout(timer.current), []);
  const lift = () => {
    if (finding || bare || aim.current || busy()) return;
    onPoint(null);
    setDrawn(true);
    to(true, LIFT_MS);
  };
  const leave = () => {
    onPoint(null);
    to(false, LEAVE_MS);
  };

  const spot = (event: MouseEvent<HTMLElement>) => {
    const { left, top } = event.currentTarget.getBoundingClientRect(), x = event.clientX - left;
    const part = partAt(lines, high, cut, x, event.clientY - top);
    return part.look === 'film' ? timeIn(part, x) : part.from;
  };
  const point = (event: PointerEvent<HTMLElement>) => {
    const front = event.target instanceof Element && event.target.closest('.prompt-cut-front');
    // 回到露着的那条画面边上：画面落下来
    if (front && aim.current) to(false, BACK_MS);
    if (!front || aim.current || up || bare || !clip || busy()) return onPoint(null);
    onPoint({ clip, lines, high, strip: event.currentTarget, seconds: spot(event), x: event.clientX });
  };
  const copy = () => {
    onCopy(prompt);
    sweep(root.current!.querySelectorAll<HTMLElement>('.prompt-run'));
    say();
  };
  const click = (event: MouseEvent<HTMLElement>) => {
    if (!bare && event.target instanceof Element && event.target.closest('.prompt-cut-words')) return copy();
    onPoint(null);
    const keyed = event.detail === 0;
    onOpen(prompt, keyed ? 0 : spot(event), keyed);
  };

  const words = (beat: number | null, hit?: Stretch) => {
    const { at, length } = spanOf(beat);
    // 搜到的在后头的，从它前面几个字写起；没有画面的地方大，靠前的不用挪
    const from = hit && (!bare || hit[0] - at > LEAD * 2) ? Math.max(at, leadIn(prompt.text, hit[0], LEAD)) : at;
    const most = beat === null ? PAGE * lines.length : MOST;
    const run = (
      <span className="prompt-run">
        <PromptWords prompt={prompt} from={from} to={Math.min(at + length, from + most)} terms={terms} fills={fills} breaks="tight" />
      </span>
    );
    return <span className="prompt-cut-words">{beat === null ? <span className="prompt-cut-columns">{run}</span> : run}</span>;
  };
  const partOf = (part: FilmPart, index: number) => {
    const hit = hitOf(part.beat);
    return (
      <span key={index} className="prompt-cut" data-hit={(hit && !bare) || undefined} style={{ left: part.x, width: part.w }}>
        {part.look === 'words' && words(part.beat, hit)}
        {look === 'beats' && part.beat !== null && (finding ? hit : drawn) && words(part.beat, hit)}
        {part.look !== 'words' && (
          <span className="prompt-cut-front">
            {part.look === 'cover' ? <Picture src={clip!.cover!.src} edge={false} /> : <Shots part={part} clip={clip!} high={high} />}
          </span>
        )}
      </span>
    );
  };
  return (
    // 用鼠标点的不要焦点：展开以后空格是放和停，不是再点一下它；点右键出菜单时，浮出来放大的那张先收掉
    <div ref={root} className="prompt-film" data-prompt={prompt.id} data-look={look} data-words={(up && !finding) || undefined}
      data-out={out || undefined} onPointerLeave={leave} onContextMenu={leave} onMouseDown={(event) => event.preventDefault()}>
      <button type="button" className="prompt-strip" data-face="" data-flier="" aria-label={`展开「${prompt.title}」`} onClick={click} onPointerMove={point}
        onPointerLeave={() => onPoint(null)} style={{ height: lines.length * (high + cut) - cut }}>
        {lines.map(({ w, parts }, n) => (
          <span key={n} className="prompt-strip-line" style={{ top: n * (high + cut), width: w, height: high }}>
            {look === 'page' && drawn && !finding && <span className="prompt-strip-page">{words(null)}</span>}
            {parts.map(partOf)}
          </span>
        ))}
      </button>
      <button type="button" className="prompt-film-foot part-focus" aria-label={`复制「${prompt.title}」的提示词`} onClick={copy}
        onPointerEnter={lift} onPointerMove={lift} onBlur={() => to(false, 0)}
        onFocus={(event) => {
          if (finding || bare || !event.currentTarget.matches(':focus-visible')) return;
          setDrawn(true);
          to(true, 0);
        }}>
        <b><Hits text={prompt.title} terms={terms} /></b>
        <Beside note={!!note}>
          {note
            ? <PromptWords prompt={prompt} from={leadIn(prompt.text, note[0], NOTE_LEAD)} to={note[1] + MOST} terms={terms} fills={fills} breaks="none" />
            : factsOf(prompt, film, home)}
        </Beside>
        <Copied said={said} />
      </button>
    </div>
  );
});

/** 一截里的几格画面，边都落在整数上 */
function Shots({ part, clip: { frames, width, height }, high }: { part: FilmPart; clip: Clip; high: number }) {
  const shots = shotsFor(part, frames, (high * width) / height), edge = (n: number) => Math.round((part.w * n) / shots.length);
  return shots.map((src, n) => <Picture key={src} src={src} edge={false} style={{ left: edge(n), width: edge(n + 1) - edge(n) }} />);
}
