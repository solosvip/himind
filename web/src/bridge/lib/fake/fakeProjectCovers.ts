// 假外框里给 GitHub 项目换封面那两条（GitHub这条线第 09 张，照后台 app/Sources/Agent/GitHubCovers/ 的样子回）：都记在内存里，刷新复原。
// 能换的几张跟着项目那一页（fakeProjectPage 摆的 project.covers）；换了以后列表那一行的封面跟着变、说它变了。
// 检查经 window.__fakeShell.covers 摆布：选文件回 pick 摆的（null 是点了取消），problem 摆了就换不成、照它的原话；pace 的「covers」管换的这一步。
import { COVERS_ADD_PATH, COVERS_PATHS, type ProjectCoverChoice } from '../coversProtocol';
import type { WireItem } from '../protocol';
import type { FakeArticles } from './fakeArticle';
import { later } from './pace';
import { picture } from './pictures';

export interface FakeCoversControls {
  pick: string | null;
  problem: string | null;
}

/** 要用假外框里的：列表的几条、每个项目点开是什么样 */
type Around = () => { items: WireItem[]; articles: FakeArticles };

/** 后台写的样子：时间写字，没有的不写 */
export const wireCovers = (covers: readonly ProjectCoverChoice[]) =>
  covers.map(({ at, src, ...one }) => ({ ...one, ...(at ? { at: at.toISOString() } : {}), ...(src ? { src } : {}) }));

export function fakeProjectCovers(around: Around, deliver: (message: unknown) => void) {
  const controls: FakeCoversControls = { pick: '/Users/me/Pictures/tidepool.png', problem: null };
  /** 每个项目原来的封面；画星图的是 null */
  const original = new Map<number, string | null>();
  const turns = new Map<number, number>();

  const wear = (id: number, covers: ProjectCoverChoice[]) => {
    const state = around(), saved = state.articles.get(id)!, item = state.items.find((one) => one.id === id)!;
    if (!original.has(id)) original.set(id, item.media?.[0]?.thumb ?? null);
    const natural = original.get(id)!, worn = covers.find((one) => one.current)!;
    const next = covers.map((one) => (one.kind === 'original' ? { ...one, src: one.current ? null : natural } : one));
    const thumb = worn.kind === 'original' ? natural : worn.src;
    const media: WireItem['media'] = thumb ? [{ kind: 'image', width: 1280, height: 640, thumb }] : [];
    state.articles.set(id, { ...saved, project: { ...saved.project!, covers: next } });
    state.items = state.items.map((one) => (one.id === id ? { ...one, media } : one));
    deliver({ type: 'changed', ids: [id] });
    return next;
  };

  async function answer(method: string, path: string, raw: string | undefined) {
    const no = (status: number, error: string) => ({ status, body: { error } });
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    const { id = 0, name } = JSON.parse(raw ?? '{}') as { id?: number; name?: string };
    const now = () => around().articles.get(id)?.project?.covers;
    if (!now()) return no(404, '找不到这个项目，可能已被删除');
    const turn = (turns.get(id) ?? 0) + 1;
    turns.set(id, turn);
    await new Promise<void>((done) => later('covers', done));
    if (controls.problem) return no(502, controls.problem);
    let covers = now()!, to = name;
    if (path === COVERS_ADD_PATH) {
      const own = covers.filter((one) => one.kind === 'own').length;
      to = `own-${1_795_000_000 + own}`;
      covers = [...covers, { name: to, kind: 'own', at: new Date(), current: false, src: picture(id + 40 + own, 1200, 600) }];
    }
    if (!covers.some((one) => one.name === to)) return no(404, '找不到这张封面，可能已被删除');
    // 接连点了几张的只换最后点的那张
    const latest = turns.get(id) === turn ? wear(id, covers.map((one) => ({ ...one, current: one.name === to }))) : covers;
    return { status: 200, body: { covers: wireCovers(latest) } };
  }

  return { controls, paths: COVERS_PATHS, answer, pick: () => ({ status: 200, body: { path: controls.pick } }) };
}
