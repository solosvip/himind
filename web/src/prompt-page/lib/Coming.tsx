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

/** 视频那面墙：一条胶片，封面在头一格，后面空着 */
export function ComingFilm({ one, high }: { one: ComingItem; high: number }) {
  const { cover } = one, wide = cover && Math.round(high * Math.min(16 / 9, cover.width / cover.height));
  return (
    <div className="prompt-film" data-coming="">
      <span className="prompt-strip" style={{ height: high }}>
        <span className="prompt-cut" style={{ left: 0, width: '100%' }}>
          {cover && <span className="prompt-cut-front" style={{ width: wide! }}><Picture src={cover.src} edge={false} /></span>}
        </span>
      </span>
      <span className="prompt-film-foot">
        <b title={one.problem ?? undefined}>{saidOf(one)}</b>
      </span>
    </div>
  );
}
