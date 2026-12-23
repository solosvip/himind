// 设置「AI 功能」里 ChatGPT 订阅写什么（本机 AI 工具第 05、11 张）：「本机 AI 工具」里 ChatGPT 那一行下面那句、功能分配里它那一项和它的模型、
// 分给它的功能眼下用不了时那一行怎么说。照 OpenAI 的 UI/UX 规定（https://developers.openai.com/siwc/ui-ux-guidelines）：
// 说清楚用的是 ChatGPT 订阅里的额度、himind 不另收费；用量在 ChatGPT 的设置里管。
import { CHATGPT_ID, type AIModels, type ChatGPTState } from '../../bridge';
import type { SelectOption } from '../../parts';
import { usedBy } from './aiFeatures';

export const CHATGPT_NAME = 'ChatGPT';

/** ChatGPT 那一行现在是哪种样子 */
export type ChatGPTLook = 'out' | 'waiting' | 'ready' | 'planOff' | 'problem';

export function chatgptLook(state: ChatGPTState): ChatGPTLook {
  if (state.signingIn) return 'waiting';
  if (state.signedIn) return state.planOff ? 'planOff' : 'ready';
  return state.problem ? 'problem' : 'out';
}

/** 那一行名字下面那句 */
export function chatgptDesc(ai: AIModels | undefined, state: ChatGPTState): string {
  const uses = ai ? usedBy(ai, CHATGPT_ID) : [];
  switch (chatgptLook(state)) {
    case 'out':
      return '使用 ChatGPT 订阅（Plus、Pro 等）中的额度';
    case 'waiting':
      return '已在浏览器中打开 OpenAI 的登录页，登录并同意后会自动回到这里';
    case 'ready':
      return `${state.email ?? '已登录'} · ${uses.length ? `用于${uses.join('、')}` : '未分配功能'}`;
    case 'planOff':
      return '没有允许 himind 使用订阅额度，请重新登录并同意';
    case 'problem':
      return inSettings(state.problem ?? '');
  }
}

/** 功能分配那一项：能用的（登录着、给了权限），或者这个功能正分给它、眼下用不了的（右边写短话） */
// 还没读到登录状态时：正分给它的照样列（不先写「未登录」再变），没分给它的先不列
export function chatgptOption(state: ChatGPTState | undefined, chosen: string): SelectOption<string> | null {
  const option = { value: CHATGPT_ID, label: CHATGPT_NAME };
  if (state === undefined) return chosen === CHATGPT_ID ? option : null;
  if (chatgptLook(state) === 'ready') return option;
  if (chosen !== CHATGPT_ID) return null;
  return { ...option, note: state.signingIn ? '正在登录' : state.signedIn ? '未允许使用额度' : '未登录' };
}

/** 分给 ChatGPT 的功能眼下用不了：那一行下面说为什么、去哪里弄好 */
export function chatgptProblem(state: ChatGPTState | undefined): string | null {
  if (!state || chatgptLook(state) === 'ready') return null;
  if (state.signingIn) return 'ChatGPT 正在登录，在浏览器中完成后即可使用';
  if (state.planOff) return 'ChatGPT 没有允许 himind 使用订阅额度，请在「本机 AI 工具」中重新登录';
  return state.problem ? `${state.problem.replace(SETTINGS_HINT, '')}，请在「本机 AI 工具」中重新登录` : 'ChatGPT 未登录，请在「本机 AI 工具」中登录';
}

/** 后台说的原因是写给翻译、校对那些地方看的，后面带着「请到设置「AI 功能」里重新登录」；在设置里只留原因，说「请重新登录」（按钮就在旁边） */
const SETTINGS_HINT = /，请到设置「(?:AI )?模型」里重新登录$/;
//（这一行的名字就是 ChatGPT，开头的「ChatGPT 的」也不再说）
const inSettings = (problem: string) =>
  SETTINGS_HINT.test(problem) ? `${problem.replace(SETTINGS_HINT, '').replace(/^ChatGPT 的/, '')}，请重新登录` : problem;

/** 功能那一行第二个框：用 ChatGPT 的哪个模型——默认（OpenAI 列的第一个），再是这个账号能用的；选过的、名单里没有的照样列在最前面 */
export function chatgptModels(state: ChatGPTState | undefined, chosen: string | undefined): SelectOption<string>[] {
  const models = state?.models ?? [];
  const listed = models.some((one) => one.id === chosen);
  const first = models[0];
  return [
    { value: '', label: first ? `默认（${first.name}）` : '默认模型' },
    ...(chosen && !listed ? [{ value: chosen, label: chosen }] : []),
    ...models.map((one) => ({ value: one.id, label: one.name })),
  ];
}

/** 功能那一行分给 ChatGPT、能用时下面那句（OpenAI 的 UI/UX 建议：模型旁边写用的是订阅额度） */
export const PLAN_NOTE = '使用 ChatGPT 订阅中的额度';

/** 测试没通、是额度用完了（不当成连不上，只说额度） */
export const isLimit = (message: string | null) => message !== null && /额度用完|429/.test(message);

/** 那一行「测试」没通时下面那句：这一行就叫 ChatGPT，开头不再说；额度用完了不是连不上，只说额度、不带接口回的原话（一行放得下，按钮不掉到下一行） */
export function chatgptFailed(message: string) {
  const short = message.replace(/^ChatGPT (的)?/, '');
  return isLimit(message) ? short.replace(/：.*$/, '') : `连接失败：${short}`;
}
