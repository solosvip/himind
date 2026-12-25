// 星图：没有封面的项目画的那一张（照 HiGitHub 的画法），纯算出来的，不调 AI、不存图。
// 星点和连线照项目在 GitHub 上的编号算，同一个项目每次都一样；颜色、左上角的图标照它的分类（projectColor.ts）。
// 拼成一张自带颜色的 svg 图，和真封面一样当图片用（淡入、悬停放大、拖走都现成）。
import { iconMarkup, type IconName } from '../../icons';

export interface StarChartInput {
  /** 项目在 GitHub 上的编号 */
  id: string;
  owner: string;
  name: string;
  color: string;
  icon: IconName;
}

/** 画布：2:1，画的时候照 400 × 200 算，出图照封面的大小（1280 × 640） */
const W = 400;
const H = 200;
const LEFT = 24;
const BASELINE = 176;
/** 名字的字号：短的最大，长的缩到最小还放不下就截断（等宽字一个字约 0.62 个字号宽） */
const MAX_NAME = 30;
const MIN_NAME = 12;
const CHAR = 0.62;
const ROOM = W - 2 * LEFT;
/** 图片里认不得令牌，照 c-text、c-text-2、白纸写成实数 */
const INK = '#1D1D1F'; // 样式例外：画进图片里的字
const SOFT = '#6E6E73'; // 样式例外：画进图片里的字
const PAPER = '#FFFFFF'; // 样式例外：图片的底
const MONO = 'ui-monospace, SF Mono, Menlo, monospace';

interface Dot {
  x: number;
  y: number;
}

const fix = (n: number) => Math.round(n * 10) / 10;
const escaped = (text: string) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;');

/** 用编号做种子的随机数，保证同一个项目每次结果一样。和 HiGitHub 同一个算法，从那边搬过来的项目星图不变，所以不用知识树那一份 */
export function seeded(seed: number) {
  let a = seed >>> 0 || 1;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** 编号都是数；万一不是，照一个个字算一个数出来 */
const seedOf = (id: string) => (/^\d+$/.test(id) ? Number(id) : [...id].reduce((sum, char) => Math.imul(sum, 31) + char.codePointAt(0)!, 7));

function shapeOf(seed: number) {
  const random = seeded(seed);
  const count = 5 + Math.floor(random() * 4);
  const points: Dot[] = [];
  for (let guard = 0; points.length < count && guard < 400; guard += 1) {
    const point = { x: 168 + random() * 204, y: 26 + random() * 112 };
    if (points.every((other) => Math.hypot(other.x - point.x, other.y - point.y) > 36)) points.push(point);
  }
  points.sort((a, b) => a.x - b.x);
  // 从最左边一颗起，每回连最近的一颗
  const chain = [points.shift()!];
  while (points.length) {
    const last = chain[chain.length - 1]!;
    const away = points.map((point) => Math.hypot(point.x - last.x, point.y - last.y));
    chain.push(points.splice(away.indexOf(Math.min(...away)), 1)[0]!);
  }
  const glow = { x: fix(58 + random() * 30), y: fix(8 + random() * 44) };
  const speck = () => ({ x: fix(random() * W), y: fix(random() * H), r: fix(0.6 + random() * 0.7), opacity: fix(0.16 + random() * 0.3) });
  const dust = Array.from({ length: 28 }, speck);
  let branch: { from: Dot; to: Dot } | null = null;
  if (chain.length > 5) {
    const from = chain[1 + Math.floor(random() * (chain.length - 3))]!;
    const to = { x: Math.min(384, from.x + 22 + random() * 30), y: Math.max(16, Math.min(150, from.y + (random() > 0.5 ? 1 : -1) * (26 + random() * 22))) };
    branch = { from, to };
  }
  const all = branch ? [...chain, branch.to] : chain;
  const brightest = Math.floor(random() * (all.length - 1));
  const stars = all.map((point, i) => ({ ...point, r: i === brightest ? 4 : fix(1.8 + random() * 1.4), brightest: i === brightest }));
  return { glow, dust, chain, branch, stars };
}

/** 名字写多大、写成什么 */
export function nameFit(name: string): { size: number; text: string } {
  const size = Math.max(MIN_NAME, Math.min(MAX_NAME, Math.floor(ROOM / (Math.max(1, name.length) * CHAR))));
  const most = Math.floor(ROOM / (size * CHAR));
  return { size, text: name.length > most ? `${name.slice(0, most - 1)}…` : name }; // 省略号例外：截断的长文
}

/** 星图的地址（data:） */
export function starChart({ id, owner, name, color, icon }: StarChartInput): string {
  const { glow, dust, chain, branch, stars } = shapeOf(seedOf(id));
  const { size, text } = nameFit(name);
  const line = (points: Dot[]) => points.map((point, i) => `${i ? 'L' : 'M'}${fix(point.x)} ${fix(point.y)}`).join('');
  const light = (star: (typeof stars)[number]) => {
    const at = `cx="${fix(star.x)}" cy="${fix(star.y)}"`;
    const halo = `<circle ${at} r="${fix(star.r * 3.2)}" opacity="${star.brightest ? 0.16 : 0.1}"/><circle ${at} r="${star.r}"/>`;
    return star.brightest ? `${halo}<circle ${at} r="1.4" fill="${PAPER}"/>` : halo;
  };
  const stop = (offset: number, opacity: number) => `<stop offset="${offset}" stop-color="${color}" stop-opacity="${opacity}"/>`;
  const word = (y: number, at: number, fill: string, weight: number, said: string) =>
    `<text x="${LEFT}" y="${y}" font-family="${MONO}" font-size="${at}" font-weight="${weight}" fill="${fill}">${escaped(said)}</text>`;
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="640" viewBox="0 0 ${W} ${H}">` +
    `<defs><radialGradient id="g" cx="${glow.x}%" cy="${glow.y}%" r="80%">${stop(0, 0.2)}${stop(0.55, 0.09)}${stop(1, 0.04)}</radialGradient></defs>` +
    `<rect width="${W}" height="${H}" fill="${PAPER}"/><rect width="${W}" height="${H}" fill="url(#g)"/>` +
    `<g fill="${color}">${dust.map((one) => `<circle cx="${one.x}" cy="${one.y}" r="${one.r}" opacity="${one.opacity}"/>`).join('')}</g>` +
    `<path d="${line(chain)}${branch ? line([branch.from, branch.to]) : ''}" fill="none" stroke="${color}" stroke-width="1.2" opacity="0.72"/>` +
    `<g fill="${color}">${stars.map(light).join('')}</g>` +
    iconMarkup(icon, { x: LEFT, y: 22, side: 20, pt: 17, color }) +
    word(BASELINE - size - 5, 11.5, SOFT, 400, owner) +
    word(BASELINE, size, INK, 600, text) +
    `</svg>`;
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
}
