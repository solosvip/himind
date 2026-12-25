// GitHub 星标走到哪一步、出了什么问题怎么说（GitHub这条线第 07 张），设置里那一页和 GitHub 首页的引导（第 19 张）共用：照后台说的走到哪一步、上回看成没有。
// 出了问题的分两种：要你去改的（没有这个用户、主页私密、密钥失效）写红字、说去哪里改；himind 自己会再来的（太频繁、断网、GitHub 出错）写几点再来，不红。
import type { GitHubStars, StarsTrouble } from '../../bridge';
import { agoText, countText, nextTimeText } from '../../shared';

export interface StarsLine {
  text: string;
  /** error：要你去改什么 */
  tone?: 'error';
}

const YOURS: readonly StarsTrouble[] = ['no_user', 'hidden', 'bad_key'];

/** 要你去改的，不是等一会儿就好的 */
export const needsYou = (stars: GitHubStars): boolean => stars.trouble !== null && YOURS.includes(stars.trouble);

/** 点过、himind 里还没有的有几个 */
export const restOf = (stars: GitHubStars): number => Math.max((stars.total ?? 0) - (stars.kept ?? 0), 0);

/** 「11:20 自动继续」；不知道等到几点的只写「稍后自动继续」 */
const back = (until: Date | null, now: Date, what: string) => `${until ? `${nextTimeText(until, now)} ` : '稍后'}${what}`;

/** 为什么没看成、怎么办 */
export function troubleText(trouble: StarsTrouble, user: string, until: Date | null, now: Date): string {
  switch (trouble) {
    case 'no_user':
      return `GitHub 上找不到用户 ${user}，可能已改名。请填写新的用户名`;
    case 'hidden':
      return `无法读取 ${user} 的星标，主页可能设为私密。请在 GitHub 上取消私密，或在下方填写只读密钥`;
    case 'bad_key':
      return '只读密钥已失效，请重新填写';
    case 'too_fast':
      return `GitHub 限制了访问频率，${back(until, now, '自动继续')}`;
    case 'offline':
      return `无法连接 GitHub，${back(until, now, '自动重试')}`;
    case 'down':
      return `GitHub 暂时无法读取星标，${back(until, now, '自动重试')}`;
  }
}

export function starsLine(stars: GitHubStars, now: Date): StarsLine {
  const { stage, user, trouble, left, got } = stars;
  if (stage === 'off' || !user) return { text: '填写后先统计你点过多少个星标，再由你选择保存哪些' };
  if (!stars.on) return { text: '已关闭，期间新点的星标会在开启后一并保存' };
  if (trouble) return { text: troubleText(trouble, user, stars.until, now), ...(needsYou(stars) ? { tone: 'error' as const } : {}) };
  if (stage === 'counting') return { text: stars.counted ? `正在统计星标，已读取 ${countText(stars.counted, ' ')} 个` : '正在统计星标' };
  if (stage === 'choosing') return { text: `点过 ${countText(stars.total ?? 0, ' ')} 个星标，himind 中已有 ${countText(stars.kept ?? 0, ' ')} 个` };
  if (left > 0) {
    const rest = `还剩 ${countText(left, ' ')} 个`;
    return { text: stars.paused ? `${stars.paused}，${back(stars.pausedUntil, now, '自动继续')}，${rest}` : `正在保存，${rest}` };
  }
  if (!stars.lookedAt) return { text: '正在查看星标' };
  return { text: [`${agoText(stars.lookedAt, now)}查看过`, got > 0 ? `已保存 ${countText(got, ' ')} 个` : '暂无新点的星标'].join(' · ') };
}
