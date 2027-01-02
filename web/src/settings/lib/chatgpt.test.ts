// 设置里 ChatGPT 订阅写什么（本机 AI 工具第 05、11 张）：那一行是哪种样子、下面那句、功能分配里它那一项和模型、分给它却用不了时怎么说。
import { expect, test } from 'vitest';
import type { AIModels, ChatGPTState } from '../../bridge';
import { chatgptDesc, chatgptFailed, chatgptLook, chatgptModels, chatgptOption, chatgptProblem, isLimit } from './chatgpt';

const out: ChatGPTState = { signedIn: false, email: null, planOff: false, signingIn: false, problem: null, models: [] };
const ready: ChatGPTState = {
  ...out,
  signedIn: true,
  email: 'someone@example.com',
  models: [
    { id: 'gpt-5.5', name: 'GPT-5.5' },
    { id: 'gpt-5.5-mini', name: 'GPT-5.5 mini' },
  ],
};
const expired: ChatGPTState = { ...out, problem: 'ChatGPT 的登录过期了，请到设置「模型」里重新登录' };
const ai = { models: [], uses: { translate: 'chatgpt' }, toolModels: {},
  efforts: {}, local: [], searching: false, looked: [], toAgree: [], toAgreeChecks: [], toAgreePictures: [],
  toAgreeVectors: [], letters: null, toAgreeWords: null } as AIModels;

test('那一行的样子：在等浏览器先算在等；登录着没给额度权限的要重新登录；没登录有原因的算出了问题', () => {
  expect(chatgptLook(out)).toBe('out');
  expect(chatgptLook({ ...out, signingIn: true })).toBe('waiting');
  // 防：重新登录时还登录着旧的，等的时候照样写成能用
  expect(chatgptLook({ ...ready, signingIn: true })).toBe('waiting');
  expect(chatgptLook(ready)).toBe('ready');
  expect(chatgptLook({ ...ready, planOff: true })).toBe('planOff');
  expect(chatgptLook(expired)).toBe('problem');
});

test('那一行下面那句：能用写账号和用在哪；出了问题写原因，后台写给别处的「到设置里」在设置里换成「请重新登录」', () => {
  expect(chatgptDesc(ai, ready)).toBe('someone@example.com · 用于翻译');
  expect(chatgptDesc(undefined, ready)).toBe('someone@example.com · 未分配功能');
  // 防：人就在设置里，还叫他「到设置「AI 模型」里」
  expect(chatgptDesc(ai, expired)).toBe('登录过期了，请重新登录');
  expect(chatgptDesc(ai, { ...ready, planOff: true })).toContain('没有允许 himind 使用订阅额度');
});

test('功能分配的那一项：能用才列；正分给它、眼下用不了的照样列、右边写短话；还没读到状态不先写「未登录」', () => {
  expect(chatgptOption(ready, '')).toEqual({ value: 'chatgpt', label: 'ChatGPT' });
  expect(chatgptOption(out, '')).toBeNull();
  expect(chatgptOption(out, 'chatgpt')).toEqual({ value: 'chatgpt', label: 'ChatGPT', note: '未登录' });
  expect(chatgptOption({ ...ready, planOff: true }, 'chatgpt')?.note).toBe('未允许使用额度');
  expect(chatgptOption({ ...out, signingIn: true }, 'chatgpt')?.note).toBe('正在登录');
  expect(chatgptOption(undefined, 'chatgpt')).toEqual({ value: 'chatgpt', label: 'ChatGPT' });
  expect(chatgptOption(undefined, '')).toBeNull();
});

test('分给它却用不了：功能那一行说为什么、去「本机 AI 工具」里登录；能用、还没读到的不说', () => {
  expect(chatgptProblem(ready)).toBeNull();
  expect(chatgptProblem(undefined)).toBeNull();
  expect(chatgptProblem(out)).toBe('ChatGPT 未登录，请在「本机 AI 工具」中登录');
  expect(chatgptProblem(expired)).toBe('ChatGPT 的登录过期了，请在「本机 AI 工具」中重新登录');
});

test('选它的哪个模型：默认写出是哪个；选过、名单里没有的照样列在前面（防：名单变了，框里选着一个看不见的）', () => {
  expect(chatgptModels(ready, undefined).map((one) => one.label)).toEqual(['默认（GPT-5.5）', 'GPT-5.5', 'GPT-5.5 mini']);
  expect(chatgptModels(ready, 'gpt-old').map((one) => one.value)).toEqual(['', 'gpt-old', 'gpt-5.5', 'gpt-5.5-mini']);
  expect(chatgptModels(out, undefined)).toEqual([{ value: '', label: '默认模型' }]);
});

test('认得出额度用完了（只说额度，不当成连不上）', () => {
  expect(isLimit('ChatGPT 订阅的额度用完了，或者问得太频繁（429）')).toBe(true);
  expect(isLimit('ChatGPT 的接口出错（503），请稍后重试')).toBe(false);
  expect(isLimit(null)).toBe(false);
});

test('测试没通时那一行写什么：额度用完了不说成连不上、不带接口原话（一行放得下）；别的照样写连接失败和原因', () => {
  expect(chatgptFailed('ChatGPT 订阅的额度用完了，或者问得太频繁（429）：You have reached your usage limit')).toBe('订阅的额度用完了，或者问得太频繁（429）');
  expect(chatgptFailed('ChatGPT 的接口出错（503），请稍后重试')).toBe('连接失败：接口出错（503），请稍后重试');
});
