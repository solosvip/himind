// 点开一条视频提示词，在它那一排下面展开的那块：左边能放、能拖的大画面（FilmPlayer），右边题目、按钮、全文（UnfoldSide）。
// 放到哪一段，全文里那一段是黑的、别的退成灰的；点一段开头的时间，画面跳过去。平台没给视频的，左边只有封面。
import { useLayoutEffect, useRef, useState, type RefObject } from 'react';
import { laidBy } from '../../prompts';
import { filmOf } from './filmClip';
import { FilmPlayer, type PlayerHandle } from './FilmPlayer';
import { ratioName } from './pictureRows';
import { px } from './sizes';
import type { UnfoldProps } from './Unfold';
import { UnfoldSide } from './UnfoldSide';
import { filmSizes, mostWords } from './unfoldSizes';
import { useNewLead } from './useNewLead';
import './unfold.css';

export interface UnfoldFilmProps extends UnfoldProps {
  handle: RefObject<PlayerHandle | null>;
  /** 墙上那条胶片放到第几秒（收起时画面缩回那儿）；这一块没有了是 null */
  onTime(seconds: number | null): void;
}

export function UnfoldFilm({ handle, onTime, ...props }: UnfoldFilmProps) {
  const { prompt, face, width, view, state } = props, laid = laidBy(prompt), film = filmOf(laid), pad = px('--prompt-pad');
  const [at, setAt] = useState(Math.max(0, film.main)), [beat, setBeat] = useState<number | null>(null), [live, setLive] = useState(false);
  const clip = film.clips[at], words = useRef(0), first = useRef({ at, face });
  const sizes = filmSizes(clip ?? { width: 16, height: 9, src: null, frames: [] }, width, view, {
    pad, least: px('--prompt-track-min'), most: px('--prompt-track-max'), bare: px('--sp-8'), above: px('--sp-12'), bar: px('--prompt-play'),
  });
  const { stacked, gap } = sizes, high = clip ? sizes.height + sizes.under : 0;
  // 字那一栏先排好（它是里面的，先跑），再报整块多高
  useLayoutEffect(() => state.report((stacked && high ? high + gap : 0) + words.current + 2 * pad));
  useLayoutEffect(() => () => onTime(null), []);
  /** 换到第几段，从头放起；换了大小，叫墙重新量这一块 */
  const show = (index: number) => {
    setAt(index);
    setLive(false);
    state.onFace(0);
  };
  useNewLead(prompt, () => {
    first.current = { at: Math.max(0, film.main), face: 0 };
    show(first.current.at);
  });

  const playable = clip !== undefined && clip.src !== null, { seconds } = clip ?? film;
  const facts = [seconds && `${Math.max(1, Math.round(seconds))} 秒`, clip?.sized && ratioName(clip.width, clip.height)].filter((one): one is string => !!one);
  return (
    <div className="prompt-in" data-prompt={prompt.id} data-stacked={stacked || undefined} style={{ gap }} role="group" aria-label={prompt.title}>
      {clip && playable && (
        <FilmPlayer key={`${at} ${clip.url}`} {...{ clip, sizes, handle }} prompt={laid} start={at === first.current.at ? first.current.face : 0}
          auto={!state.still} gone={state.gone} onBeat={setBeat} onLive={() => setLive(true)} onTime={(now) => onTime(at === film.main ? now : 0)}>
          {film.clips.length > 1 && (
            <span className="prompt-clips">
              视频
              {film.clips.map((_, index) => (
                <button key={index} type="button" className="part-focus" aria-label={`第 ${index + 1} 段视频`} aria-current={index === at || undefined}
                  onClick={() => show(index)}>
                  {index + 1}
                </button>
              ))}
            </span>
          )}
        </FilmPlayer>
      )}
      {clip && !playable && (
        <div className="prompt-screen" data-fly="" data-part="face" style={{ width: sizes.width, height: sizes.height }}>
          {clip.cover && <img src={clip.cover.src} alt="" draggable={false} />}
          <span className="prompt-pill">没有视频</span>
        </div>
      )}
      <UnfoldSide {...props} wide={clip && !stacked ? width - sizes.width - gap : width} tall={stacked ? 0 : high}
        most={mostWords(view, pad, stacked, !high)} facts={facts} onLaid={(tall) => void (words.current = tall)} live={live && prompt.segments.length > 1}
        beats={playable && prompt.segments.length > 1 ? { on: beat, onGo: (one) => handle.current?.go(prompt.segments[one]!.start + 0.02) } : null} />
    </div>
  );
}
