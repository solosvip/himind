// 正在来的一条占的那一格，写着走到哪了。好了原处换成真的那几条，没有的悄悄拿走。
import { Picture } from '../../parts';
import type { ComingItem } from '../../prompts';
import './filmCell.css';

const PHASE = { waiting: '等待整理', downloading: '正在下载图片', finding: '正在找出提示词', failed: '整理失败' } as const;
export const saidOf = ({ phase, problem }: ComingItem) => problem ?? PHASE[phase];

/** 图片那面墙：封面往上抬一截，露出那一行；图还没下好的是一张空纸 */
export function Coming({ one }: { one: ComingItem }) {
  return (
    <div className="prompt-pic" data-up="name" data-coming="">
      <span className="prompt-back">
        <span className="prompt-foot">
          <b title={one.problem ?? undefined}>{saidOf(one)}</b>
        </span>
      </span>
      <span className="prompt-face">{one.cover?.src && <Picture src={one.cover.src} data-on="" />}</span>
    </div>
  );
}

/** 视频、前端那两面墙：和别的格子一样大，封面铺满 */
export function ComingFilm({ one, high }: { one: ComingItem; high: number }) {
  return (
    <div className="prompt-film" data-coming="">
      <span className="prompt-shot" style={{ height: high }}>
        {one.cover?.src && <span className="prompt-shot-part"><Picture src={one.cover.src} edge={false} /></span>}
      </span>
      <span className="prompt-film-foot">
        <span><b title={one.problem ?? undefined}>{saidOf(one)}</b></span>
        <span />
      </span>
    </div>
  );
}
