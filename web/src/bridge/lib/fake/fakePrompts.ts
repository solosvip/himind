// 假外框里整理提示词那两条（提示词第 01 张，照后台 app/Sources/Agent/Prompts/PromptRoutes.swift 的样子回）：记在内存里，刷新复原。
// 点了先排着，再放一步是在找、又一步是找完（pace 的「prompts」管这两步），找完什么样照 controls.outcome。没选模型（uses.promptGather）时回 428。
// 网址带 ?live 照正式版的样子：提示词还没放出来，两条都说没有。
import type { WireItem } from '../protocol';
import { GATHER_PATH, PROMPTS_PATHS } from '../promptsProtocol';
import { later } from './pace';

interface Run {
  phase: 'waiting' | 'downloading' | 'finding' | 'done' | 'failed';
  made?: number;
  missed?: number;
  none?: string;
  problem?: string;
}

export interface FakePromptsControls {
  /** 这一版画不画提示词 */
  shown: boolean;
  /** 每条收藏整理到哪了 */
  runs: Map<number, Run>;
  /** 找完什么样 */
  outcome: Run;
  /** 直接把一条摆成这样，说它变了 */
  put(id: number, run: Run): void;
}

type Around = () => { ai: { uses: Record<string, string | undefined> }; items: readonly WireItem[] };

export function fakePrompts(around: Around, deliver: (message: unknown) => void) {
  const controls: FakePromptsControls = {
    shown: !new URLSearchParams(globalThis.location?.search ?? '').has('live'),
    runs: new Map(),
    outcome: { phase: 'done', made: 3 },
    put(id, run) {
      controls.runs.set(id, run);
      deliver({ type: 'changed', ids: [id] });
    },
  };
  const no = (status: number, error: string) => ({ status, body: { error } });

  async function answer(method: string, path: string, raw: string | undefined, params = new URLSearchParams()) {
    if (!controls.shown) return no(404, `没有这个接口：${path}`);
    if (path === GATHER_PATH) {
      if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
      const { id = 0 } = JSON.parse(raw ?? '{}') as { id?: number };
      const item = around().items.find((one) => one.id === id);
      if (!item || item.source === 'github') return no(404, '找不到这条收藏，可能已被删除');
      if (item.needs_completion) return no(409, '这条收藏目前只有链接，还没有内容');
      if (!around().ai.uses.promptGather) return no(428, '未选择模型，请在设置的「AI 功能」中为「整理提示词」选择');
      controls.put(id, { phase: 'waiting' });
      later('prompts', () => {
        controls.put(id, { phase: 'finding' });
        later('prompts', () => controls.put(id, controls.outcome));
      });
      return { status: 200, body: { phase: 'waiting' } };
    }
    if (!params.has('id')) return no(400, 'id 要写收藏的编号');
    const run = controls.runs.get(Number(params.get('id')));
    return run ? { status: 200, body: run } : no(404, '这条收藏没有整理过提示词');
  }

  return { controls, paths: PROMPTS_PATHS, answer };
}
