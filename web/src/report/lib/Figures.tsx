// 从收藏、提示词里拿来的图和视频，并排的几张一样高、不裁：各占多宽照图自己的宽窄分。指着视频就放（不出声），点了在右边打开它出自哪一条。
// 加载不出来的收起来，不留一块空白。
import { useState, type CSSProperties, type ReactNode } from 'react';
import type { ReportFigure, ReportSource } from '../../bridge';
import { Icon } from '../../icons';
import { Picture } from '../../parts';
import { titleOf } from './readReport';

export interface FiguresProps {
  figures: readonly ReportFigure[];
  sources: readonly ReportSource[];
  /** 每张下面写的 */
  says: readonly ReactNode[];
  onOpen(source: ReportSource): void;
}

/** 一排最多几张；太长、太宽的截到这么个样子 */
const ROW = 3, TALLEST = 0.56, WIDEST = 2.4;
/** 量出来以前先当是这样 */
const GUESS = { film: 16 / 9, image: 4 / 3 };

const ratioOf = (one: ReportFigure, seen: number | undefined) =>
  Math.min(WIDEST, Math.max(TALLEST, one.width && one.height ? one.width / one.height : (seen ?? GUESS[one.film ? 'film' : 'image'])));

export function Figures({ figures, sources, says, onOpen }: FiguresProps) {
  const [lost, setLost] = useState<ReadonlySet<number>>(new Set()), [seen, setSeen] = useState<Record<number, number>>({});
  const all = figures.map((one, at) => ({ one, at })), rows: (typeof all)[] = [];
  const kept = all.filter(({ at }) => !lost.has(at));
  // 四张排成两排两张，不剩一张单着
  const most = kept.length === 4 ? 2 : ROW;
  for (let at = 0; at < kept.length; at += most) rows.push(kept.slice(at, at + most));
  return rows.map((row) => {
    const shapes = row.map(({ one, at }) => ratioOf(one, seen[at])), sum = shapes.reduce((a, b) => a + b, 0);
    return (
      <div key={row[0]!.at} className="rp-pics" style={{ '--rp-sum': sum, '--rp-n': row.length } as CSSProperties}>
        {row.map(({ one, at }, n) => (
          <Shot
            key={at}
            {...{ one, onOpen }}
            say={says[at]}
            source={sources.find((from) => from.key === one.key)}
            shape={shapes[n]!}
            onSize={(shape) => setSeen((was) => (was[at] === shape ? was : { ...was, [at]: shape }))}
            onLost={() => setLost((was) => new Set([...was, at]))}
          />
        ))}
      </div>
    );
  });
}

interface ShotProps extends Pick<FiguresProps, 'onOpen'> {
  one: ReportFigure;
  say: ReactNode;
  source: ReportSource | undefined;
  shape: number;
  onSize(shape: number): void;
  onLost(): void;
}

function Shot({ one, say, source, shape, onOpen, onSize, onLost }: ShotProps) {
  const [on, setOn] = useState(false), [playing, setPlaying] = useState(false);
  const still = one.film ? one.poster : one.src, film = one.film ? one.src : null, gone = !source || source.gone;
  const name = one.text || (source ? titleOf(source).slice(0, 40) : ''), leave = () => { setOn(false); setPlaying(false); };
  return (
    <figure style={{ flex: `${shape} 1 0` }}>
      <button type="button" className="rp-shot part-focus" style={{ aspectRatio: shape }} aria-label={gone ? name : `${name}，打开出处`}
        aria-disabled={gone || undefined} onClick={() => !gone && onOpen(source)} onPointerEnter={() => setOn(true)} onPointerLeave={leave}>
        {/* 没有封面的视频：露它自己的头一帧 */}
        {still ? (
          <Picture src={still} alt="" edge={false} onFail={onLost}
            onLoadCapture={({ target: el }) => el instanceof HTMLImageElement && el.naturalHeight > 0 && onSize(el.naturalWidth / el.naturalHeight)} />
        ) : film && (
          <video src={film} muted playsInline preload="metadata" tabIndex={-1} onError={onLost}
            onLoadedMetadata={({ currentTarget: el }) => { onSize(el.videoWidth / el.videoHeight); el.currentTime = FIRST; }} />
        )}
        {film && on && (
          <video className="rp-live" src={film} muted loop autoPlay playsInline tabIndex={-1} data-on={playing || undefined}
            onPlaying={() => setPlaying(true)} />
        )}
        {film && <span className="rp-play" data-off={playing || undefined}><Icon name="play" size="sm" /></span>}
      </button>
      {say && <figcaption>{say}</figcaption>}
    </figure>
  );
}

/** 苹果的内核只读到开头时一帧都不画，要跳一下 */
const FIRST = 0.1;
