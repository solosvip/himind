// 假外框里把一条外文提示词翻成中文的那条路（提示词第 08 张，照后台 app/Sources/Agent/Prompts/PromptRoutes.swift 的样子回）。
// 翻着时一步一步走到几成（pace 的「promptChinese」管），翻好、存进那一条才回；正翻着的再点，等同一回。
// 没给「外文翻译」选模型（uses.translate）的回 428；controls.problem 写了话的，翻到一半断在那儿，照它回 502。
import { chineseOf, isForeign } from './chineseSamples';
import { pause } from './pace';
import type { WireChinese, WirePrompt } from './promptSamples';

/** 一步走到几成 */
const STEPS = [0, 35, 70];

export interface FakePromptChinese {
  /** 翻到一半断了：为什么 */
  problem: string | null;
}

interface Around {
  find(id: number): WirePrompt | undefined;
  /** 选了模型没有 */
  ready(): boolean;
  save(id: number, chinese: WireChinese): void;
}

export function fakePromptChinese({ find, ready, save }: Around) {
  const controls: FakePromptChinese = { problem: null };
  /** 正在翻的：提示词的编号 → 那一回、翻到几成 */
  const runs = new Map<number, Promise<{ status: number; body: unknown }>>(), percents = new Map<number, number>();
  /** 编的那份中文，照原文记：题目会被改 */
  const known = new Map<string, WireChinese>();
  const no = (status: number, error: string) => ({ status, body: { error } });

  async function run(id: number) {
    for (const percent of STEPS) {
      percents.set(id, percent);
      await pause('promptChinese');
      if (percent && controls.problem) return no(502, controls.problem);
    }
    const prompt = find(id)!;
    save(id, known.get(prompt.text) ?? chineseOf(prompt));
    return { status: 200, body: { changed: [id] } };
  }

  return {
    controls,
    /** 编出来的一条：是外文的记着它的中文；有一条从头就有中文 */
    faced(one: WirePrompt): WirePrompt {
      if (!isForeign(one)) return one;
      const chinese = chineseOf(one);
      known.set(one.text, chinese);
      return { ...one, foreign: true, ...(one.title === '会呼吸的山' && { chinese }) };
    },
    async answer(method: string, id: number) {
      if (method === 'GET') return percents.has(id) ? { status: 200, body: { percent: percents.get(id) } } : no(404, '没有在翻译这条提示词');
      const prompt = find(id);
      if (!prompt) return no(404, '找不到这条提示词，可能已被删除');
      if (prompt.chinese) return { status: 200, body: { changed: [] } };
      if (!prompt.foreign) return no(409, '原文已是中文，无需翻译');
      if (!ready()) return no(428, '未选择模型，请在设置的「AI 功能」中为「翻译」选择');
      const going = runs.get(id) ?? run(id).finally(() => (runs.delete(id), percents.delete(id)));
      runs.set(id, going);
      return going;
    },
  };
}
