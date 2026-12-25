// 一片星（GitHub这条线第 19 张）：第一次收藏星标项目时，GitHub 首页那一块的底。收了几成就亮起几成，一座座连成星座；没亮的是淡灰的小点。
// 和没有封面的项目画的星图（starChart）是同一套画法：星点、光晕、细线，颜色也从分类的那几种里取。位置是算好的，每次都一样。
import { COLORS } from './projectColor';
import { seeded } from './starChart';
import './starSky.css';

/** 画布多大：和那一块差不多扁，窄了从左边裁；星只画在右边，左边是字 */
const W = 1100;
const H = 240;
const LEFT = 430;
const STARS = 74;
/** 两颗星至少隔多远、一座星座几颗 */
const APART = 34;
const SEED = 20261225;

interface Star {
  x: number;
  y: number;
  r: number;
  color: string;
  /** 连到同一座里的上一颗 */
  from: Star | null;
}

const fix = (n: number) => Math.round(n * 10) / 10;

function layout(): Star[] {
  const random = seeded(SEED), spots: { x: number; y: number }[] = [];
  for (let guard = 0; spots.length < STARS && guard < 6000; guard += 1) {
    // 越靠右越密
    const spot = { x: fix(LEFT + (W - LEFT - 24) * random() ** 0.7), y: fix(20 + random() * (H - 40)) };
    if (spots.every((one) => Math.hypot(one.x - spot.x, one.y - spot.y) > APART)) spots.push(spot);
  }
  const groups: Star[][] = [];
  while (spots.length) {
    const color = COLORS[groups.length % COLORS.length]!, size = 4 + Math.floor(random() * 4), group: Star[] = [];
    // 从最右边一座座往左连：收得越多，亮的一片越往左铺
    const right = Math.max(...spots.map((one) => one.x));
    let last = spots.splice(spots.findIndex((one) => one.x === right), 1)[0]!;
    group.push({ ...last, r: fix(2 + random() * 1.6), color, from: null });
    while (group.length < size && spots.length) {
      const away = spots.map((one) => Math.hypot(one.x - last.x, one.y - last.y)), near = Math.min(...away);
      if (near > 2.4 * APART) break;
      last = spots.splice(away.indexOf(near), 1)[0]!;
      group.push({ ...last, r: fix(1.6 + random() * 1.6), color, from: group.at(-1)! });
    }
    groups.push(group);
  }
  return groups.flat();
}

const sky = layout();

/** lit：亮起几成（0～1）；只要有一点就至少亮一颗 */
export function StarSky({ lit, className = '' }: { lit: number; className?: string }) {
  const count = lit > 0 ? Math.max(1, Math.floor(Math.min(1, lit) * sky.length)) : 0;
  return (
    <svg className={`star-sky ${className}`} viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="xMaxYMid slice" aria-hidden="true" data-lit={count}>
      {sky.map((star, n) => (
        <g key={n} data-on={n < count || undefined} style={{ color: star.color }}>
          {star.from && <line x1={star.from.x} y1={star.from.y} x2={star.x} y2={star.y} />}
          <circle className="star-sky-halo" cx={star.x} cy={star.y} r={fix(star.r * 3.2)} />
          <circle className="star-sky-dot" cx={star.x} cy={star.y} r={star.r} />
        </g>
      ))}
    </svg>
  );
}
