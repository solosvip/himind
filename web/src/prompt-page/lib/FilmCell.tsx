// 墙上的一格（视频、前端两类）：一格画面占满，都是 16:9；底下一条照分段断开的细线，再两行字：名字，几秒、什么模型。
// 指着就从头放，不出声，细线跟着走，第二行换成这几秒在演什么；指着细线的哪一处就跳到哪一秒。没有视频的（平台没给、还没下载），左右划着看各段在演什么。
// 点画面在那一排下面展开，从正放到的那一秒接着放；点名字是复制。
// 竖的、方的摆不满：有一格格画面的并排摆两三个时刻，只有一张封面的居中，背后垫它自己放大虚化的一张。连封面都没有的，写它做什么。
import { memo, useEffect, useMemo, useRef, useState, type MouseEvent, type PointerEvent } from 'react';
import type { Prompt } from '../../bridge';
import { Picture, reducedMotion, tokenMs } from '../../parts';
import { hitsIn, laidBy, leadIn } from '../../prompts';
import { clockText } from '../../shared';
import { Copied, useCopied } from './Copied';
import { filmOf, longText, type Film } from './filmClip';
import { cutsOf } from './filmCuts';
import { stillOf } from './filmFaces';
import { FilmRule, playedTo, useRule } from './FilmRule';
import { partIn, timeAt } from './filmRows';
import type { CellProps } from './KindWall';
import { LiveFilm, type LiveHandle } from './LiveFilm';
import { Hits, PromptWords } from './PromptWords';
import { px } from './sizes';
import './promptWords.css';
import './filmCell.css';

/** 停多久才算指着 */
const POINT_MS = 150;
/** 搜到的那一处前面带几个字、一共写多少 */
const LEAD = 14, MOST = 200;
/** 格子里最多写几句 */
const LINES = 5;
/** 说不准多长的 */
const UNKNOWN = 15;

/** 第二行平时写的。视频：什么模型、几秒、有几步，没有视频的说一声；前端：它做什么，这句已经写在格子里的（没有画面）写模型 */
function factsOf({ prompt, film, steps, home, still }: { prompt: Prompt; film: Film; steps: number; home: string | null; still: boolean }): string {
  const { model, line, kind } = prompt, clip = film.clips[film.main], filmed = kind === 'video';
  return [
    filmed || !line || !still ? model : line, steps > 0 && `共 ${steps + 1} 步`, filmed && film.seconds && longText(film.seconds),
    clip ? !clip.here && (clip.src ? '视频未下载' : filmed && '没有视频') : '没有画面', home,
  ].filter(Boolean).join(' · ');
}

export const FilmCell = memo(function FilmCell({ prompt, steps, home, width, height, terms, fills, out, busy, onOpen, onCopy }: CellProps) {
  const laid = laidBy(prompt), film = filmOf(laid), clip = film.clips[film.main], high = height - px('--prompt-film-foot');
  const cuts = useMemo(() => clip?.cuts ?? cutsOf(film.seconds ?? UNKNOWN, laid.segments), [clip, film, laid]), rule = useRule(cuts, width);
  const [live, setLive] = useState<'off' | 'on' | 'gone'>('off'), [lost, setLost] = useState(false), [beat, setBeat] = useState<number | null>(null);
  const [said, say] = useCopied(), root = useRef<HTMLDivElement>(null), played = useRef<HTMLSpanElement>(null), player = useRef<LiveHandle>(null);
  const timer = useRef(0), waiting = useRef(false), at = useRef(0), on = live === 'on';
  const plays = !!clip?.here && !lost && !reducedMotion(), still = stillOf(clip);
  // 放不了、也没有哪段写了在演什么的，指着没东西可看，细线就不动
  const shows = plays || laid.segments.some((one) => one.line);
  const hit = terms.length ? hitsIn(prompt.text, terms)[0] : undefined;

  /** 到第几秒：细线黑到哪、是哪一段 */
  const light = (seconds: number) => {
    at.current = seconds;
    if (played.current) played.current.style.clipPath = playedTo(rule, seconds);
    setBeat(rule.parts[partIn(rule, seconds)]!.beat);
  };
  const wait = (ms: number, then: () => void) => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(then, ms);
  };
  useEffect(() => () => window.clearTimeout(timer.current), []);
  const leave = () => {
    waiting.current = false;
    window.clearTimeout(timer.current);
    if (live !== 'on') return;
    setLive('gone');
    wait(tokenMs('--t-swap'), () => setLive('off'));
  };
  useEffect(() => void (out && leave()), [out]);
  /** 鼠标在这一格里：停一小会儿就放起来 */
  const point = (event: PointerEvent<HTMLElement>) => {
    const x = event.clientX - event.currentTarget.getBoundingClientRect().left;
    const ruled = event.target instanceof Element && !!event.target.closest('.prompt-rule-hold');
    const start = plays && !ruled ? 0 : timeAt(rule, Math.min(width, Math.max(0, x)));
    if (on) {
      if (ruled) player.current?.go(start);
      if (ruled || !plays) light(start);
    } else if (shows && !waiting.current && !out && !busy()) {
      waiting.current = true;
      wait(POINT_MS, () => {
        waiting.current = false;
        light(start);
        setLive('on');
        if (ruled) queueMicrotask(() => player.current?.go(start));
      });
    }
  };
  const open = (event: MouseEvent) => onOpen(prompt, on && plays ? at.current : 0, event.detail === 0);
  const copy = () => {
    onCopy(prompt);
    say();
  };

  const line = on && beat !== null ? laid.segments[beat]?.line : null;
  const playing = live !== 'off' && plays && <LiveFilm ref={player} src={clip.src!} gone={!on} onTime={light} onLost={() => setLost(true)} />;
  return (
    // 用鼠标点的不要焦点：展开以后空格是放和停，不是再点一下它
    <div ref={root} className="prompt-film" data-prompt={prompt.id} data-on={on || undefined} data-out={out || undefined}
      onPointerEnter={point} onPointerMove={point} onPointerLeave={leave} onContextMenu={leave} onMouseDown={(event) => event.preventDefault()}>
      <button type="button" className="prompt-shot" data-face="" data-flier="" aria-label={`${out ? '收起' : '展开'}「${prompt.title}」`} style={{ height: high }}
        onClick={open} onBlur={leave}
        onFocus={(event) => {
          if (!shows || !event.currentTarget.matches(':focus-visible')) return;
          light(0);
          setLive('on');
        }}>
        {!still && <span className="prompt-shot-words">{wordsOf(laid)}</span>}
        {still && still.panes.length === 0 && (
          <>
            <img className="prompt-shot-haze" src={still.src} alt="" draggable={false} />
            <span className="prompt-shot-whole" style={{ aspectRatio: still.ratio }}>
              <Picture src={still.src} edge={false} />
              {playing}
            </span>
          </>
        )}
        {still?.panes.map((src, n) => (
          <span key={n} className="prompt-shot-part" data-stage={n === still.stage || undefined}>
            <Picture src={src} edge={false} />
            {n === still.stage && playing}
          </span>
        ))}
        {steps.length > 0 && <Before steps={steps} />}
      </button>
      <span className="prompt-rule-hold" style={{ top: high }}><FilmRule line={rule} played={played} /></span>
      <button type="button" className="prompt-film-foot part-focus" aria-label={`复制「${prompt.title}」的提示词`} onClick={copy}>
        <span>
          <b><Hits text={prompt.title} terms={terms} /></b>
          <Copied said={said} />
        </span>
        <span key={line ?? ''} data-told={line ? '' : undefined}>
          {hit && !line ? (
            <PromptWords prompt={prompt} from={leadIn(prompt.text, hit[0], LEAD)} to={hit[1] + MOST} terms={terms} fills={fills} breaks="none" />
          ) : line ? (
            <><time>{clockText(laid.segments[beat!]!.start)}</time>{line}</>
          ) : (
            factsOf({ prompt, film, steps: steps.length, home, still: still !== null })
          )}
        </span>
      </button>
    </div>
  );
});

/** 连封面都没有的，格子里写什么：它做什么，或者一段段在演什么，都没有的写原文开头 */
function wordsOf({ line, segments, text }: Prompt): string {
  const told = segments.flatMap((one) => one.line ?? []).slice(0, LINES);
  return line ?? (told.length ? told.join('\n') : text.slice(0, MOST));
}

/** 一套的：前几步做的图，排在画面角上 */
function Before({ steps }: { steps: readonly Prompt[] }) {
  const pictures = steps.flatMap(({ media }) => media.find((one) => one.small ?? one.src) ?? []).slice(0, 4);
  return (
    <span className="prompt-before" aria-hidden="true">
      {pictures.map((one, n) => <img key={n} src={(one.small?.src ?? one.src)!} alt="" draggable={false} />)}
    </span>
  );
}
