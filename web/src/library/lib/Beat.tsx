// 视频提示词条目页上那根时间线：整根是整条片子，竖道是换镜头的地方，下面写从第几秒起；挤得放不下的不写。
import { ticks, type Film } from './text';
import './beat.css';

export function Beat({ film }: { film: Film }) {
  return (
    <div className="kb-beat" aria-hidden="true">
      <i />
      {ticks(film).map((tick) => (
        <span key={tick.at} style={{ left: `${(tick.at / film.seconds) * 100}%` }} data-end={tick.at === film.seconds || undefined}>
          {tick.label !== null && <em>{tick.label}</em>}
        </span>
      ))}
    </div>
  );
}
