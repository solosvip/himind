// 假外框里「保存后自动翻译」那一条路（待定第 274 张，照后台 app/Sources/Agent/AutoTranslate/ 的样子回）：都记在内存里，刷新复原。
// 几条没翻、排着几条照 controls 里的数，检查经 window.__fakeShell.autoTranslate 摆布；点了「全部翻译」一步翻好 perStep 条（pace 的「autoTranslate」管这一步）。
// 没选翻译用的模型时补翻照后台回 428。一条收藏自己写着在等、没翻成的样子在 fakeTranslate.ts 的 auto。
import { AUTO_TRANSLATE_PATH, type AutoTranslate, type AutoTranslateAction } from '../translateProtocol';
import { later } from './pace';

export interface FakeAutoTranslateControls extends Omit<AutoTranslate, 'until'> {
  /** ISO 8601 */
  until: string | null;
  perStep: number;
}

const ACTIONS: readonly AutoTranslateAction[] = ['on', 'off', 'fill', 'stop', 'retry'];

export function fakeAutoTranslate(model: () => string | undefined) {
  const controls: FakeAutoTranslateControls = {
    on: true, items: 0, prompts: 0, letters: 0, waiting: 0, filling: 0, failed: 0, stopped: null, held: null, until: null, perStep: 20,
  };
  const ok = () => {
    const { on, items, prompts, letters, waiting, filling, failed, stopped, held, until } = controls;
    const holding = waiting > 0 && !stopped && held;
    const why = { ...(stopped ? { stopped } : {}), ...(holding ? { held, ...(until ? { until } : {}) } : {}) };
    return { status: 200, body: { on, items, prompts, letters, waiting, filling, failed, ...why } };
  };
  const no = (status: number, error: string) => ({ status, body: { error } });
  const go = () =>
    later('autoTranslate', () => {
      if (!controls.waiting || controls.stopped || controls.held) return;
      const done = Math.min(controls.waiting, controls.perStep);
      controls.waiting -= done;
      controls.filling = Math.max(0, controls.filling - done);
      if (controls.waiting) go();
    });
  /** 点补翻以前有多少没翻，停下时放回去 */
  let before = { items: 0, prompts: 0, letters: 0 };

  async function answer(method: string, _path: string, raw: string | undefined) {
    if (method === 'GET') return ok();
    if (method !== 'POST') return no(405, `${AUTO_TRANSLATE_PATH} 不收 ${method}`);
    const { action } = JSON.parse(raw ?? '{}') as { action?: AutoTranslateAction };
    if (!action || !ACTIONS.includes(action)) return no(400, 'action 要写 on、off、fill、stop、retry 里的一个');
    const { items, prompts, letters, waiting, filling, failed } = controls;
    if (action === 'on' || action === 'off') controls.on = action === 'on';
    if (action === 'fill') {
      if (!model()) return no(428, '尚未选择翻译模型，请在设置的「AI 功能」中选择');
      before = { items, prompts, letters };
      const count = items + prompts;
      Object.assign(controls, { items: 0, prompts: 0, letters: 0, waiting: waiting + count, filling: filling + count, stopped: null, held: null });
      go();
    }
    if ((action === 'stop' || action === 'off') && filling) Object.assign(controls, { ...before, waiting: waiting - filling, filling: 0 });
    if (action === 'retry') {
      Object.assign(controls, { waiting: waiting + failed, failed: 0, stopped: null, held: null });
      go();
    }
    return ok();
  }

  return { controls, paths: [AUTO_TRANSLATE_PATH] as readonly string[], answer };
}
