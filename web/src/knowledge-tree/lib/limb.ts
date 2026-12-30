// 主干、分支、下级分支那一页怎么排：下面每一层一组，一个主题一行；左下角一束线长上来，每组分出去一股，停在各行的叶子上。
// 只算位置，不碰画布和网页。
import type { KnowledgeBranch, KnowledgeNode, TopicRow } from '../../bridge';
import { clamp, mix, pointOn, POINTS } from '../../strands';
import type { Measure } from './arrange';
import type { Size } from './grow';

/** 下面分着组时，一组不到六个主题全列，多了列最近更新的四个 */
const FEW = 5;
const HEAD = 4;
/** 一页最多画这么多根线；多了一根代表几条收藏 */
const MOST = 520;
/** 第一行上面、最后一行下面（底下的框在这儿）各留多少，两组之间多隔多少 */
const TOP = 112;
const FOOT = 116;
const GAP = 26;
const ROW = { low: 58, high: 76 };
/** 下面还归着别的主题的那一行，多一行小名字，高一截 */
const BELOW = 20;
const MOST_LEAVES = 7;
/** 左边竖写的名字占到哪（宽窗口、窄窗口）；下面那束线和组名都从它右边起 */
const NAME_CLEAR = { wide: 100, narrow: 48 };
/** 内容区窄到这个数，名字换小号（样式里同一档） */
const NARROW = 760;
/** 页面最矮按这么高排 */
const LOWEST = 360;
/** 组名、它后面那个数的字号；一行题目的字号、行高，它右边空出来的（样式里同一档） */
const NAME_SIZE = 18;
const COUNT_SIZE = 12;
const TITLE = { size: 19, line: 27, right: 24 };
/** 窄窗口里，最靠右的叶子到字留多少 */
const CLEAR = 28;

export interface LimbLeaf {
  key: string;
  x: number;
  y: number;
  radius: number;
  turn: number;
  updatedAt: string;
  fresh: boolean;
}

type Says = { topic: TopicRow; more: null } | { topic: null; more: { node: KnowledgeNode; count: number } };

export type LimbRow = Says & {
  key: string;
  y: number;
  /** 它归谁，从细到粗（走动时照它接） */
  kin: readonly string[];
  /** 穿过叶子的那一小截 */
  bar: Float64Array;
  leaves: readonly LimbLeaf[];
};

export interface LimbName {
  node: KnowledgeNode;
  /** 底下几个主题，归在别的主题下面的也算（和左栏那个数一样） */
  count: number;
  left: number;
  /** 坐在自己那股线上面 */
  y: number;
  /** 它那一组的头一行（那一行的 key）：键盘和读屏先到组名，再到它底下几行 */
  first: string;
}

export interface LimbStrand {
  key: string;
  kin: readonly string[];
  path: Float64Array;
  updatedAt: string;
  fresh: boolean;
  /** 从上到下第几（0 到 1） */
  order: number;
}

export interface Limbed extends Size {
  /** 叶子从哪条竖线开始、字从哪开始 */
  faceX: number;
  textLeft: number;
  rows: readonly LimbRow[];
  names: readonly LimbName[];
  strands: readonly LimbStrand[];
  /** 一根线代表几条收藏 */
  per: number;
}

type Draft = Says & { items: number; updatedAt: string; group: KnowledgeNode };

function groupsOf(page: KnowledgeBranch) {
  return page.groups
    .map((group) => {
      // 直接挂在这一处底下的自成一组，全列；下一层的组只列最近更新的几个（后台给的就是最近更新的在前）
      const own = group.node.id === page.node.id;
      const shown = own || group.topics <= FEW ? group.rows : group.rows.slice(0, HEAD);
      const rows: Draft[] = shown.map((topic) => ({ topic, more: null, items: topic.items, updatedAt: topic.updatedAt, group: group.node }));
      const rest = group.topics - shown.length;
      if (!own && rest > 0) {
        const listed = shown.reduce((sum, topic) => sum + topic.items, 0), beneath = shown.reduce((sum, topic) => sum + topic.below.length, 0);
        // 归在列出来的几个下面的，收藏也在这一处的总数里：照个数分，不全算到没列出来的头上
        const items = Math.max(rest, Math.round(((group.node.items - listed) * rest) / (rest + beneath)));
        // 没列出来的都不比列出来的最后一个新
        const updatedAt = shown[shown.length - 1]?.updatedAt ?? '';
        rows.push({ topic: null, more: { node: group.node, count: rest }, items, updatedAt, group: group.node });
      }
      return { node: own ? null : group.node, count: group.node.topics, rows };
    })
    .filter((group) => group.rows.length);
}

/** 一行的叶子：主题是它的几个方面；「还有」那一行是几片代表 */
function leavesOf(draft: Draft, key: string, x: number, step: number, y: number, since: string): LimbLeaf[] {
  const leaf = (updatedAt: string, i: number, of: number, radius: number): LimbLeaf => ({
    key: `${key}|${i}`,
    x: x + i * step,
    y,
    radius,
    // 最后一片朝前，别的上下交错
    turn: i === of - 1 ? 90 : i % 2 ? 152 : 28,
    updatedAt,
    fresh: updatedAt >= since,
  });
  if (draft.topic) {
    const facets = draft.topic.facets.slice(0, MOST_LEAVES);
    const list = facets.length ? facets : [{ updatedAt: draft.topic.updatedAt }];
    const radius = 10 + Math.min(3, draft.items / 6);
    return list.map((facet, i) => leaf(facet.updatedAt, i, list.length, radius));
  }
  const many = Math.min(draft.more.count, clamp(Math.round(Math.sqrt(draft.more.count)), 3, MOST_LEAVES));
  return Array.from({ length: many }, (_, i) => leaf(draft.updatedAt, i, many, 12));
}

const straight = (x0: number, x1: number, y: number) => {
  const path = new Float64Array(POINTS * 2);
  for (let i = 0; i < POINTS; i++) {
    path[i * 2] = mix(x0, x1, i / (POINTS - 1));
    path[i * 2 + 1] = y;
  }
  return path;
};

export function layLimb(page: KnowledgeBranch, box: Size, measure: Measure, since: string): Limbed {
  const width = box.width;
  const h = Math.max(box.height, LOWEST);
  const faceX = width >= 1400 ? 560 : width >= 900 ? 470 : Math.max(150, Math.round(width * 0.34));
  // 窗口窄了，左下角那束线整个收窄
  const scale = Math.min(1, faceX / 470);
  const step = scale < 1 ? 15 : 19;
  const groups = groupsOf(page);
  const count = groups.reduce((sum, group) => sum + group.rows.length, 0);
  // 字从哪开始：宽的照最多几片叶子留，每一页都在同一条竖线上；窄的照这一页真有几片，省下的给题目
  const ends = (draft: Draft) => leavesOf(draft, '', faceX, step, 0, since).map((leaf) => leaf.x + leaf.radius);
  const tip = Math.max(faceX, ...groups.flatMap((group) => group.rows.flatMap(ends)));
  const textLeft = Math.min(faceX + MOST_LEAVES * step + 10, width > NARROW ? Infinity : Math.round(tip) + CLEAR);
  // 宽的：题目、一句话、小名字三样都有的加高。窄的不写一句话：题目一行放不下、折成两行的加高
  const folds = (name: string) => measure(name, TITLE.size, true) > width - TITLE.right - textLeft;
  const more = ({ topic }: Draft) => (width > NARROW ? (topic?.line && topic.below.length ? BELOW : 0) : topic && folds(topic.name) ? TITLE.line : 0);
  const room = GAP * Math.max(0, groups.length - 1) + groups.reduce((sum, group) => sum + group.rows.reduce((some, row) => some + more(row), 0), 0);
  const rowHeight = clamp((h - TOP - FOOT - room) / Math.max(1, count), ROW.low, ROW.high);
  const height = Math.max(h, TOP + rowHeight * count + room + FOOT);
  let y = TOP + rowHeight / 2 + Math.max(0, h - FOOT - TOP - rowHeight * count - room) * 0.18;

  const up = [...page.path].reverse().map((ref) => ref.id);
  const total = groups.reduce((sum, group) => sum + group.rows.reduce((some, row) => some + row.items, 0), 0);
  const per = total <= MOST ? 1 : Math.ceil(total / MOST);
  const f0 = faceX - 30 * scale;

  const placed = groups.map((group) => {
    const rows = group.rows.map((draft) => {
      const at = y + more(draft) / 2;
      y += rowHeight + more(draft);
      const key = draft.topic ? draft.topic.id : `more:${draft.group.id}`;
      const here = draft.group.id === page.node.id ? [page.node.id, ...up] : [draft.group.id, page.node.id, ...up];
      const kin = draft.topic ? [draft.topic.id, ...here] : here;
      const leaves = leavesOf(draft, key, faceX, step, at, since);
      const bar = straight(f0, leaves[leaves.length - 1]!.x, at);
      const says: Says = draft.topic ? { topic: draft.topic, more: null } : { topic: null, more: draft.more };
      const row: LimbRow = { ...says, key, y: at, kin, bar, leaves };
      return { row, strands: Math.max(1, Math.round(draft.items / per)), updatedAt: draft.updatedAt };
    });
    y += GAP;
    return { group, rows };
  });

  // 下面分着组：一组一股；到了最里面：一行就是一股
  const lone = groups.length === 1 && !groups[0]!.node;
  const twigs = placed.flatMap(({ group, rows }) =>
    lone
      ? rows.map((one) => ({ node: null, count: 0, rows: [one], y: one.row.y, thin: true }))
      : [{ node: group.node, count: group.count, rows, y: (rows[0]!.row.y + rows[rows.length - 1]!.row.y) / 2, thin: false }],
  );

  const all = placed.reduce((sum, one) => sum + one.rows.reduce((some, row) => some + row.strands, 0), 0);
  // 线束跟着窗口变细；中线在哪先照定稿，挤到名字底下就往右让
  const spread = Math.min(1.35, (104 * scale) / Math.max(1, all));
  const half = (all * spread) / 2;
  const root = Math.max(178 * scale, (width > NARROW ? NAME_CLEAR.wide : NAME_CLEAR.narrow) + half);
  const bottom = height + 70;
  // 树干从左下角斜着进来，往上略微有弯
  const lean = (yy: number) =>
    -150 * scale * Math.pow(Math.max(0, (yy - (height - h) - 60) / (h - 60)), 2.4) + 9 * scale * Math.sin(yy / 150);

  const strands: LimbStrand[] = [];
  const names: LimbName[] = [];
  let index = 0;
  for (const twig of twigs) {
    const inTwig = twig.rows.reduce((sum, one) => sum + one.strands, 0);
    const mine: Float64Array[] = [];
    let nth = 0;
    for (const { row, strands: many, updatedAt } of twig.rows) {
      for (let j = 0; j < many; j++, index++, nth++) {
        const x = root + (index - all / 2) * spread;
        const atTwig = (nth - (inTwig - 1) / 2) * (twig.thin ? Math.min(0.9, 15 / inTwig) : Math.min(1.15, 46 / inTwig));
        const atRow = (j - (many - 1) / 2) * Math.min(0.9, 15 / many);
        const leaf = row.leaves[Math.floor((j * row.leaves.length) / many)]!;
        const path = new Float64Array(POINTS * 2);
        let o = 0;
        const put = (px: number, py: number) => {
          path[o++] = px;
          path[o++] = py;
        };
        // 下面九个点是树干：从页面底下到分叉处。曲线不穿过骨架点，挪一点让它贴着想要的那条弧
        const fork = twig.y + 122;
        const rise = (bottom - fork) / 8;
        const trunk = (yy: number) => x + lean(yy);
        for (let n = 0; n < 9; n++) {
          const yy = bottom - n * rise;
          put(trunk(yy) - (trunk(yy - rise) - 2 * trunk(yy) + trunk(yy + rise)) / 6, yy);
        }
        // 上面九个点：拐出去成一股，走到这一行，停在叶子上
        put(trunk(twig.y + 92) + 2 * scale, twig.y + 92);
        put(trunk(twig.y + 46) + 18 * scale, twig.y + 46 + atTwig * 0.6);
        put(272 * scale, twig.y + 9 + atTwig);
        put(340 * scale, twig.y + atTwig);
        put(mix(340 * scale, f0, 0.47), mix(twig.y + atTwig, row.y + atRow, 0.18));
        put(mix(340 * scale, f0, 0.75), mix(twig.y + atTwig, row.y + atRow, 0.86));
        put(f0, row.y + atRow);
        put(leaf.x - 8, row.y + atRow * 0.7);
        put(leaf.x, row.y);
        mine.push(path);
        strands.push({ key: `${row.key}|${j}`, kin: row.kin, path, updatedAt, fresh: updatedAt >= since, order: row.y / height });
      }
    }
    if (!twig.node) continue;
    // 组名量过再放：它占的那一段里，自己那股线最高到哪，名字就坐在那上面
    const left = Math.max(254 * scale, root + half + 14);
    const words = left + 8 + measure(twig.node.name, NAME_SIZE, true);
    const end = words + (twig.count > FEW ? 44 : 4);
    let sit = twig.y;
    for (const path of mine) {
      for (let i = 9; i < 15; i++) {
        for (let q = 0; q < 8; q++) {
          const [px, py] = pointOn(path, i, q / 8);
          if (px > left && px < end) sit = Math.min(sit, py);
        }
      }
    }
    // 也不碰叶子：名字、后面那个数，哪样伸到叶子底下的那一截，整个坐到叶子上面去
    const tail = words + (twig.count > FEW ? 8 + measure(String(twig.count), COUNT_SIZE, false) : 0) + 4;
    for (const { row } of twig.rows) for (const leaf of row.leaves) if (leaf.x - leaf.radius < tail) sit = Math.min(sit, leaf.y - leaf.radius * 1.1 + 4);
    names.push({ node: twig.node, count: twig.count, left, y: sit, first: twig.rows[0]!.row.key });
  }

  const rows = placed.flatMap((one) => one.rows.map((row) => row.row));
  return { width, height, faceX, textLeft, rows, names, strands, per };
}
