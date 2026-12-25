// 第一次把 GitHub 星标收进来，走到哪一步了（GitHub这条线第 19 张）：填用户名 → 统计 → 选收哪些 → 收着 → 收完。只算，不碰页面。
// 和设置「GitHub 星标」是同一份数据，在哪边填、在哪边选都一样。收着的那一块照 begun（记在本机网页里）认是不是头一回：
// 平时新点的几个星标自己收进来，不出这一块；一下子有很多没收的也算（在设置里开始的、好久没开 himind）。
import type { GitHubStars } from '../../bridge';
import { needsYou } from '../../projects';

/** 还有这么多没收：不是平时新点的几个 */
export const MANY = 10;

export type StartStep =
  /** 还没填用户名 */
  | 'ask'
  | 'counting'
  | 'choosing'
  /** 要用户去改：主页私密、密钥失效、改名了 */
  | 'stuck'
  | 'running'
  /** 用户按了暂停 */
  | 'paused'
  | 'done';

export interface Start {
  step: StartStep;
  /** 这一回一共收几个、收了几个 */
  total: number;
  got: number;
}

/** none：GitHub 的项目一个都没有；begun：这一回已经开始了、还没点「完成」。回 null 是这一块不出来 */
export function startOf(stars: GitHubStars | null, { none, begun }: { none: boolean; begun: boolean }): Start | null {
  if (!stars) return null;
  const { stage, user, on, left, got } = stars;
  const at = (step: StartStep): Start => ({ step, total: got + left, got });
  if (stage === 'off' || !user) return none ? at('ask') : null;
  const first = stage !== 'following';
  if (!first && !begun && left < MANY && !(none && needsYou(stars))) return null;
  if (needsYou(stars)) return at('stuck');
  if (first) return at(stage);
  return at(left === 0 ? 'done' : on ? 'running' : 'paused');
}

/** 那片星亮几成 */
export function litOf(start: Start, counted: number | null): number {
  switch (start.step) {
    case 'ask':
    case 'stuck':
      return 0;
    // 统计时还不知道一共几个：越数越多，最多亮到一半
    case 'counting':
      return Math.min(0.5, (counted ?? 0) / 1000);
    case 'choosing':
      return 0.5;
    case 'done':
      return 1;
    default:
      return start.total ? start.got / start.total : 0;
  }
}
