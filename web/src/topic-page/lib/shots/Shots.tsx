// 原图：看中的是画面的那几条，页上带着它们的图和片子，一样高排成一排。片子指着就放，点哪张去那条收藏。
import type { MouseEvent } from 'react';
import type { SourceItem, Topic } from '../../../bridge';
import './shots.css';

type Shot = Topic['shots'][number];

interface ShotsProps {
  shots: Topic['shots'];
  sources: readonly SourceItem[];
  onOpen(key: string): void;
}

/** 指着就放，挪开停在开头 */
const play = ({ currentTarget }: MouseEvent) => void currentTarget.querySelector('video')?.play().catch(() => {});
function rest({ currentTarget }: MouseEvent) {
  const film = currentTarget.querySelector('video');
  if (film) Object.assign(film, { currentTime: 0 }).pause();
}

function Look({ thumb, film }: Pick<Shot, 'thumb' | 'film'>) {
  return film ? <video src={film} poster={thumb} muted loop playsInline preload="none" /> : <img src={thumb} alt="" draggable={false} />;
}

export function Shots({ shots, sources, onOpen }: ShotsProps) {
  const from = new Map(sources.map((one) => [one.key, one]));
  return (
    <ul className="tp-shots">
      {shots.map(({ item, width, height, ...look }, i) => (
        <li key={i} style={{ flexGrow: width / height, aspectRatio: width / height }}>
          <button
            type="button"
            className="part-focus"
            aria-label={`打开「${from.get(item)?.title ?? '原文'}」`}
            onClick={() => onOpen(item)}
            onMouseEnter={play}
            onMouseLeave={rest}
          >
            <Look {...look} />
          </button>
        </li>
      ))}
    </ul>
  );
}
