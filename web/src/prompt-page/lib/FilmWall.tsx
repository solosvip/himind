// 视频、前端那两面墙：格子一样大（gridRows），一格是 FilmCell，点开在那一排下面展开（UnfoldFilm）。
// 前端是让写代码的 AI 做出看得见的东西的：存下来的多半是演示视频，看法和视频一样。
import { useCallback, useRef } from 'react';
import { FilmBundle } from './bundleCells';
import { ComingFilm } from './Coming';
import type { Entry } from './entries';
import { FilmCell } from './FilmCell';
import type { PlayerHandle } from './FilmPlayer';
import { gridRows } from './gridRows';
import { KindWall, type KindWallProps } from './KindWall';
import { gridSpace, px } from './sizes';
import { Unfold } from './Unfold';
import { UnfoldFilm } from './UnfoldFilm';

export function FilmWall({ label = '视频提示词', ...props }: KindWallProps & { label?: string }) {
  const { width } = props, player = useRef<PlayerHandle | null>(null);
  const arrange = useCallback((some: readonly Entry[]) => gridRows(some.length, width, gridSpace()), [width]);
  return (
    <KindWall {...props} label={label} gap={px('--prompt-film-row')} arrange={arrange}
      play={() => player.current !== null && (player.current.toggle(), true)}
      flight={{ round: [px('--r-xs'), px('--r-row')], lead: 0 }} renderCell={(cell) => <FilmCell {...cell} />}
      renderBundle={(cell) => <FilmBundle {...cell} />} renderComing={(one, box) => <ComingFilm one={one} high={box.h - px('--prompt-film-foot')} />}
      renderPanel={(panel) => (panel.prompt.kind === 'image' ? <Unfold {...panel} /> : <UnfoldFilm {...panel} handle={player} />)} />
  );
}

export const WebWall = (props: KindWallProps) => <FilmWall {...props} label="前端提示词" />;
