// 假外框里 GitHub 首页要的几样（GitHub这条线第 11 张，照后台的 ProjectHomeDesk 回）：原简介、话题照编造的那些项目写，介绍用点开看到的那一份（fakeIntros，自己改过的照改过的）；
// 哪几个是刚收进来的、介绍写到哪了，检查经 window.__fakeShell.projectHome 摆布。
import type { IntroState } from '../articleProtocol';
import { PROJECT_HOME_PATH, PROJECT_HOME_PATHS, PROJECT_TAGS_PATH } from '../projectHomeProtocol';
import type { ProjectIntro } from '../projectIntro';
import type { WireItem } from '../protocol';
import { wireIntro, type FakeArticles } from './fakeArticle';
import { fakeIntro } from './fakeIntros';

export interface FakeProjectHomeControls {
  /** 刚收进来的那几个（收藏编号） */
  fresh: number[];
  /** 介绍写到哪了；没列的照有没有介绍 */
  states: Record<number, IntroState>;
}

const TOPICS = [['cli', 'terminal'], ['self-hosted', 'docker'], ['design-system', 'react'], ['llm', 'agents'], ['macos', 'swift']];

/** 标签表里的几个；没用上的也列着 */
const TABLE = ['知识库问答', '本地 AI', '开发工具', '设计素材', '视频制作'];

export function fakeProjectHome(items: () => readonly WireItem[], articles: () => FakeArticles, deliver: (message: unknown) => void) {
  const controls: FakeProjectHomeControls = { fresh: [], states: {} };
  /** 点开看过、改过的照那一份；没有的照项目的名字 */
  const introOf = (item: WireItem): ProjectIntro | undefined =>
    articles().get(item.id)?.project?.intro ?? fakeIntro(item.lead.replace(/-\d+$/, ''), item.article?.summary ?? '')?.intro;
  const tags = () => {
    const counted = (part: 'tags' | 'tech', table: readonly string[]) => {
      const counts = new Map(table.map((name) => [name, 0]));
      for (const item of projects()) for (const tag of introOf(item)?.[part] ?? []) counts.set(tag, (counts.get(tag) ?? 0) + 1);
      return [...counts].map(([name, count]) => ({ name, count })).sort((a, b) => b.count - a.count);
    };
    return { usage: counted('tags', TABLE), tech: counted('tech', []) };
  };
  const projects = () => items().filter((item) => item.source === 'github' && !item.trashed);
  const one = (item: WireItem) => {
    const found = fakeIntro(item.lead.replace(/-\d+$/, ''), item.article?.summary ?? '');
    const intro = introOf(item);
    const state = controls.states[item.id] ?? (intro ? undefined : { phase: 'idle' as const });
    return {
      id: item.id,
      topics: TOPICS[item.id % TOPICS.length],
      license: 'MIT',
      fresh: controls.fresh.includes(item.id),
      ...(found ? { description: found.description } : {}),
      ...(intro ? { intro: wireIntro(intro) } : {}),
      ...(state ? { state } : {}),
    };
  };
  async function answer(method: string, path: string, _raw: string | undefined, query?: URLSearchParams) {
    if (path === PROJECT_HOME_PATH && method === 'GET') {
      const asked = query?.get('ids')?.split(',').map(Number);
      return { status: 200, body: { projects: projects().filter((item) => !asked || asked.includes(item.id)).map(one) } };
    }
    if (path === PROJECT_TAGS_PATH && method === 'GET') return { status: 200, body: tags() };
    if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    const ids = controls.fresh;
    controls.fresh = [];
    if (ids.length) deliver({ type: 'changed', ids });
    return { status: 200, body: { ok: true } };
  }
  return { controls, paths: PROJECT_HOME_PATHS, answer };
}
