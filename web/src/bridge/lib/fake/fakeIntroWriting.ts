// 假外框里 AI 写项目介绍那几条（GitHub这条线第 08 张，照后台 app/Sources/Agent/GitHubIntros/ 的样子回）：都记在内存里，刷新复原。
// 几个没介绍、排着几个照 controls 里的数，检查经 window.__fakeShell.intros 摆布；补写一步写好 perStep 个，单写一个的一步写好，
// 写成什么样、没写成写什么也在 controls 里（pace 的「intros」管这一步）。没选模型（uses.projectIntro）时照后台回 428。
import type { SavedArticle } from '../articleProtocol';
import { INTROS_PATH, INTROS_PATHS, type ProjectIntros } from '../introsProtocol';
import type { ProjectIntro } from '../projectIntro';
import type { FakeArticles } from './fakeArticle';
import { later } from './pace';

export interface FakeIntrosControls extends Omit<ProjectIntros, 'until'> {
  /** ISO 8601 */
  until: string | null;
  perStep: number;
  /** 单写一个时写不成，写这句原因；null 是写得成 */
  problem: string | null;
  /** 单写一个写成什么样 */
  written: ProjectIntro;
}

/** 要用假外框里的：选了哪个模型、每个项目点开是什么样 */
type Around = () => { ai: { uses: Record<string, string | undefined> }; articles: FakeArticles };

export function fakeIntroWriting(around: Around, deliver: (message: unknown) => void) {
  /** 改一个项目点开时的几样、说它变了；没有这个项目回 false */
  const patch = (id: number, change: Partial<NonNullable<SavedArticle['project']>>): boolean => {
    const { articles } = around(), saved = articles.get(id);
    if (!saved?.project) return false;
    articles.set(id, { ...saved, project: { ...saved.project, ...change } });
    deliver({ type: 'changed', ids: [id] });
    return true;
  };
  const controls: FakeIntrosControls = {
    missing: 0, waiting: 0, filling: 0, failed: 0, stopped: null, held: null, until: null, perStep: 20, problem: null,
    written: {
      line: '一句命令开关桌上那盏编出来的台灯', about: '装好以后在终端里打一句命令，台灯就亮了。它还能把几盏灯编成一组，离开桌子时一起关掉。',
      abilities: ['一句命令开灯', '几盏灯编成一组'], scenes: ['半夜写代码，不想起身', '离开桌子时一起关掉'],
      usage: { forms: ['命令行'], selfHost: false, needsKey: true }, aliases: ['台灯遥控器', '关灯用的'], tags: ['生活兴趣', '开发工具'], tech: ['Swift'],
    },
  };
  const ok = () => {
    const { missing, waiting, filling, failed, stopped, held, until } = controls;
    const holding = waiting > 0 && !stopped && held;
    const why = { ...(stopped ? { stopped } : {}), ...(holding ? { held, ...(until ? { until } : {}) } : {}) };
    return { status: 200, body: { missing, waiting, filling, failed, ...why } };
  };
  const no = (status: number, error: string) => ({ status, body: { error } });
  const fill = () =>
    later('intros', () => {
      if (!controls.filling || controls.stopped || controls.held) return;
      const done = Math.min(controls.filling, controls.perStep);
      controls.filling -= done;
      controls.waiting -= done;
      if (controls.filling) fill();
    });

  async function answer(method: string, path: string, raw: string | undefined) {
    if (method === 'GET' && path === INTROS_PATH) return ok();
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    const body = JSON.parse(raw ?? '{}') as { action?: string; id?: number };
    if (body.action !== 'stop' && !around().ai.uses.projectIntro) return no(428, '未选择模型，请在设置的「AI 功能」中为「GitHub 项目介绍」选择');
    if (path === INTROS_PATH) {
      const { missing, waiting, filling, failed } = controls;
      if (body.action === 'stop') Object.assign(controls, { missing: missing + filling, waiting: waiting - filling, filling: 0 });
      else if (body.action === 'fill') {
        Object.assign(controls, { missing: 0, waiting: waiting + missing, filling: filling + missing, stopped: null });
        fill();
      } else {
        Object.assign(controls, { waiting: waiting + failed, failed: 0, stopped: null, held: null });
        fill();
      }
      return ok();
    }
    const id = body.id ?? 0;
    if (!patch(id, { introState: { phase: 'waiting', problem: null } })) return no(404, '找不到这个项目，可能已被删除');
    later('intros', () => {
      const { problem, written } = controls;
      patch(id, problem ? { introState: { phase: 'failed', problem } } : { intro: written, introState: null });
    });
    return ok();
  }

  return { controls, paths: INTROS_PATHS, answer };
}
