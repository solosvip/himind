// 视频那面墙：一条提示词一条胶片，长短就是秒数，怎么排在 filmRows；一条胶片是 FilmCell，点开在那一排下面展开（UnfoldFilm）。
// 指着胶片浮出来的那一格整面墙共用一份（Loupe），一滚就收。收起时画面缩回胶片上正放到的那一刻。
import { useCallback, useEffect, useRef } from 'react';
import type { Prompt } from '../../bridge';
import { scrollParent } from '../../parts';
import { laidBy } from '../../prompts';
import { FilmBundle } from './bundleCells';
import { ComingFilm } from './Coming';
import type { Entry } from './entries';
import { FilmCell, type FilmPoint } from './FilmCell';
import { filmOf, type Film } from './filmClip';
import type { PlayerHandle } from './FilmPlayer';
import { filmRows, linesOf, scaleOf, spotAt } from './filmRows';
import { KindWall, type KindWallProps } from './KindWall';
import { Loupe, type LoupeHandle } from './Loupe';
import { filmSpace, px } from './sizes';
import { UnfoldFilm } from './UnfoldFilm';
import type { Rect } from './wallMotion';

/** 正在来的还不知道多长，先占十五秒；合集也占这么宽 */
const FIXED: Film = { clips: [], main: -1, strip: false, seconds: null, lay: 15 };
const filmIn = ({ prompt: seen }: Entry) => {
  const prompt = seen && laidBy(seen);
  return { film: prompt ? filmOf(prompt) : FIXED, prompt };
};

export function FilmWall(props: KindWallProps) {
  const { width } = props, root = useRef<HTMLDivElement>(null), loupe = useRef<LoupeHandle>(null), player = useRef<PlayerHandle | null>(null);
  const seen = useRef<{ id: number; seconds: number } | null>(null);
  const arrange = useCallback((some: readonly Entry[]) => filmRows(some.map(filmIn), width, filmSpace()), [width]);
  const onPoint = useCallback((at: FilmPoint | null) => (at ? loupe.current?.point(at) : loupe.current?.hide()), []);
  useEffect(() => {
    const area = scrollParent(root.current), hide = () => loupe.current?.hide(true);
    area?.addEventListener('scroll', hide, { passive: true });
    return () => area?.removeEventListener('scroll', hide);
  }, []);

  /** 画面从胶片上的哪一块飞起来：正对那一刻，高和胶片一样，照画面自己的比例；没有画面的是封面那一格 */
  const faceAt = (prompt: Prompt, cell: HTMLElement): Rect | null => {
    const laid = laidBy(prompt), film = filmOf(laid), clip = film.clips[film.main], space = filmSpace(), { high } = scaleOf(width, space);
    const { left, top } = cell.getBoundingClientRect(), lines = linesOf(film, laid, cell.offsetWidth, width, space);
    if (!clip) return null;
    if (!film.strip) return clip.cover && { left, top, width: lines[0]!.parts[0]!.w, height: high };
    const { line, x } = spotAt(lines, seen.current?.id === prompt.id ? seen.current.seconds : 0), long = lines[line]!.w;
    const wide = Math.min((high * clip.width) / clip.height, long);
    return { left: left + Math.min(long - wide, Math.max(0, x - wide / 2)), top: top + line * (high + space.cut), width: wide, height: high };
  };
  return (
    <div ref={root} className="prompt-films">
      <KindWall {...props} label="视频提示词" gap={px('--sp-32')} arrange={arrange} faceAt={faceAt}
        again={(seconds) => player.current?.go(seconds)} play={() => player.current !== null && (player.current.toggle(), true)}
        renderComing={(one) => <ComingFilm one={one} high={scaleOf(width, filmSpace()).high} />}
        flight={{ round: [px('--r-xs'), px('--r-row')], lead: 0 }} renderBundle={(cell) => <FilmBundle {...cell} />}
        renderCell={(cell) => <FilmCell {...cell} wall={width} onPoint={onPoint} />}
        renderPanel={(panel) => (
          <UnfoldFilm {...panel} handle={player}
            onTime={(seconds) => {
              const { id } = panel.prompt;
              if (seconds !== null) seen.current = { id, seconds };
              else if (seen.current?.id === id) seen.current = null;
            }} />
        )} />
      <Loupe ref={loupe} />
    </div>
  );
}
