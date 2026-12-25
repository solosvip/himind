// 假外框答「这一篇存下了什么」（公众号这条线第 18 张，articleProtocol.ts）：平时都有原版、不是试读；
// 检查经 window.__fakeShell.articles 换成没有原版、只有试读的（set(编号, {...})，再叫 refresh 或换一篇就重新问）；
// 摆上 videos 就是原版里有视频（第 25 张），点「转写」时假的转写就地改它们的 transcript、说这一条变了，详情再问就带着。
import { ARTICLE_PATH, parseSavedArticle, type SavedArticle } from '../articleProtocol';
import type { FakeReply } from './fakePages';
import { wireCovers } from './fakeProjectCovers';
import type { ProjectIntro } from '../projectIntro';
import type { WireItem } from '../protocol';

export type FakeArticles = Map<number, Partial<SavedArticle>>;

export function answerArticle(articles: FakeArticles, items: readonly WireItem[], path: string, params: URLSearchParams): FakeReply | null {
  if (path !== ARTICLE_PATH) return null;
  const id = Number(params.get('id'));
  if (!items.some((item) => item.id === id)) return { status: 404, body: { error: '没有这一条' } };
  // 和后台一样：没有的正文不写这一项
  const { text, project, ...rest } = { original: true, trial: false, text: null, project: null, ...articles.get(id) };
  const body = { ...rest, ...(text === null ? {} : { text }), ...(project ? { project: wireProject(project) } : {}) };
  // 和后台写的一样读得懂（写错了这里先发现）
  if (!parseSavedArticle(body)) return { status: 500, body: { error: '假外框编的文章读不懂' } };
  return { status: 200, body };
}

/** 后台写的几个词连着的名字用下划线：介绍写到哪了，介绍里「怎么用上」那两样 */
function wireProject({ intro, draft, introState, covers, redraw: _, ...plain }: NonNullable<SavedArticle['project']>) {
  const rest = { ...plain, covers: wireCovers(covers), ...(introState ? { intro_state: introState } : {}) };
  return { ...rest, ...(intro ? { intro: wireIntro(intro) } : {}), ...(draft ? { draft: wireIntro(draft) } : {}) };
}

/** 后台写的介绍：空的几样不写，名字用下划线 */
export function wireIntro({ usage, edited, ...said }: ProjectIntro) {
  return {
    ...said,
    ...(usage ? { usage: { forms: usage.forms, self_host: usage.selfHost, needs_key: usage.needsKey } } : {}),
    ...(edited.length ? { edited } : {}),
  };
}
