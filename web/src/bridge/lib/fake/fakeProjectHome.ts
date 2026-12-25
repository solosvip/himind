// 假外框里 GitHub 首页要的几样（GitHub这条线第 11 张，照后台的 ProjectHomeDesk 回）：原简介、话题照编造的那些项目写，介绍用点开看到的那一份（fakeIntros）；
// 哪几个是刚收进来的、介绍写到哪了，检查经 window.__fakeShell.projectHome 摆布。
import type { IntroState } from '../articleProtocol';
import { PROJECT_HOME_PATH, PROJECT_HOME_PATHS } from '../projectHomeProtocol';
import type { WireItem } from '../protocol';
import { fakeIntro } from './fakeIntros';

export interface FakeProjectHomeControls {
  /** 刚收进来的那几个（收藏编号） */
  fresh: number[];
  /** 介绍写到哪了；没列的照有没有介绍 */
  states: Record<number, IntroState>;
}

const TOPICS = [['cli', 'terminal'], ['self-hosted', 'docker'], ['design-system', 'react'], ['llm', 'agents'], ['macos', 'swift']];

export function fakeProjectHome(items: () => readonly WireItem[], deliver: (message: unknown) => void) {
  const controls: FakeProjectHomeControls = { fresh: [], states: {} };
  const one = (item: WireItem) => {
    const found = fakeIntro(item.lead.replace(/-\d+$/, ''), item.article?.summary ?? '');
    const state = controls.states[item.id] ?? (found ? undefined : { phase: 'idle' as const });
    return {
      id: item.id,
      topics: TOPICS[item.id % TOPICS.length],
      license: 'MIT',
      fresh: controls.fresh.includes(item.id),
      ...(found ? { intro: wire(found.intro), description: found.description } : {}),
      ...(state ? { state } : {}),
    };
  };
  async function answer(method: string, path: string, _raw: string | undefined, query?: URLSearchParams) {
    if (path === PROJECT_HOME_PATH && method === 'GET') {
      const asked = query?.get('ids')?.split(',').map(Number);
      const projects = items().filter((item) => item.source === 'github' && !item.trashed && (!asked || asked.includes(item.id)));
      return { status: 200, body: { projects: projects.map(one) } };
    }
    if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    const ids = controls.fresh;
    controls.fresh = [];
    if (ids.length) deliver({ type: 'changed', ids });
    return { status: 200, body: { ok: true } };
  }
  return { controls, paths: PROJECT_HOME_PATHS, answer };
}

/** 后台写的是下划线 */
function wire({ usage, ...rest }: NonNullable<ReturnType<typeof fakeIntro>>['intro']) {
  return { ...rest, ...(usage ? { usage: { forms: usage.forms, self_host: usage.selfHost, needs_key: usage.needsKey } } : {}) };
}
