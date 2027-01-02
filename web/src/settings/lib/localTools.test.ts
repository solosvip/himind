import { describe, expect, it } from 'vitest';
import type { AILocalTool, AIModels } from '../../bridge';
import { featureOptions, featureProblem, localDesc, modelOptions, nameOf, toolFor } from './localTools';

const tool = (over: Partial<AILocalTool>): AILocalTool => ({
  id: 'claude',
  name: 'Claude Code',
  state: 'ready',
  note: '用你的 Claude 订阅',
  version: '2.1.336',
  path: '/x/claude',
  models: [
    { id: 'fable', name: 'fable' },
    { id: 'opus', name: 'opus' },
  ],
  ...over,
});
const agyOut = tool({ id: 'agy', name: 'Antigravity', state: 'not_logged_in', note: '还没登录：在终端里运行 agy 登录', models: [] });
const ai = (over: Partial<AIModels>): AIModels => ({
  models: [{ id: 'm1', name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'g', hasKey: true }],
  uses: {},
  toolModels: {},
  efforts: {},
  local: [],
  searching: false,
  looked: [],
  toAgree: [], toAgreeChecks: [], toAgreePictures: [], toAgreeVectors: [], letters: null, toAgreeWords: null,
  ...over,
});

describe('设置「模型」里的本机 AI 工具', () => {
  it('一行下面：能用的写用的什么订阅、用在哪；用不了的只写原因和怎么办；找不到了的写找不到了、用在哪', () => {
    // 防：没登录的那一行写着「未分配功能」把原因挤掉，或者卸掉了还分着功能却看不出用在哪
    expect(localDesc(ai({ uses: { translate: 'claude' } }), tool({}))).toBe('用你的 Claude 订阅 · 用于翻译');
    expect(localDesc(ai({}), agyOut)).toBe('还没登录：在终端里运行 agy 登录');
    const gone = tool({ state: 'missing', note: '找不到了，可能已卸载或移动' });
    expect(localDesc(ai({ uses: { tidyTranscript: 'claude' } }), gone)).toBe('找不到了，可能已卸载或移动 · 用于校对');
  });

  it('功能那一行第二个框（用工具的哪个模型）：默认模型在最前，再是读到的名单；选过名单里没有的照样列出来', () => {
    // 防：名单不全时选过的那个从框里消失、框里一片空，等于悄悄换回了默认
    expect(modelOptions(tool({}), undefined).map((one) => one.label)).toEqual(['默认模型', 'fable', 'opus']);
    expect(modelOptions(tool({}), 'opus').map((one) => one.value)).toEqual(['', 'fable', 'opus']);
    expect(modelOptions(tool({}), 'claude-opus-5-5').map((one) => one.value)).toEqual(['', 'claude-opus-5-5', 'fable', 'opus']);
  });

  it('哪些功能出第二个框：分给本机 AI 工具的（找不到了的也出，选的模型还记着）；分给接口模型的、没分的不出', () => {
    // 防：分给接口模型也多出一个框；编号撞了当成本机工具
    const gone = tool({ state: 'missing', note: '找不到了，可能已卸载或移动', models: [] });
    const all = ai({ local: [tool({}), agyOut] });
    expect(toolFor(all, 'claude')?.name).toBe('Claude Code');
    expect(toolFor(ai({ local: [gone] }), 'claude')?.state).toBe('missing');
    expect([toolFor(all, 'm1'), toolFor(all, undefined), toolFor(all, 'nope')]).toEqual([undefined, undefined, undefined]);
    expect(toolFor(ai({ local: [tool({ id: 'm1' })] }), 'm1')).toBeUndefined();
  });

  it('功能的下拉框分两段：本机 AI 工具、接口模型；用不了的只在正分给这个功能时列出、右边写为什么', () => {
    // 防：两类混在一起看不出哪个是哪个；没登录的也能选上；正用着的那个卸掉以后框里一片空
    const all = ai({ local: [tool({}), agyOut] });
    expect(featureOptions(all, 'translate', '')).toEqual([
      { value: '', label: '不使用' },
      { heading: '本机 AI 工具' },
      { value: 'claude', label: 'Claude Code' },
      { heading: '接口模型' },
      { value: 'm1', label: 'Gemini 轻量' },
    ]);
    expect(featureOptions(all, 'translate', 'agy')).toContainEqual({ value: 'agy', label: 'Antigravity', note: '还没登录' });
    // 哪一类一个都没有，就不出那一段的小标题
    expect(featureOptions(ai({}), 'translate', '').filter((one) => 'heading' in one)).toEqual([{ heading: '接口模型' }]);
    expect(featureOptions(ai({ models: [], local: [tool({})] }), 'translate', '').filter((one) => 'heading' in one)).toEqual([{ heading: '本机 AI 工具' }]);
  });

  it('语义搜索只列本地模型和向量模型：本地的没下载时写上，名字写得出来（防：选了翻译用的模型去算向量；没下载的点了才知道）', () => {
    const vectors = { id: 'm7', name: '按意思找', url: 'https://openrouter.ai/api/v1', model: 'v', hasKey: true, embedding: true as const };
    const all = ai({ models: [...ai({}).models, vectors], local: [tool({})] });
    expect(featureOptions(all, 'semanticSearch', '', null, '未下载')).toEqual([
      { value: '', label: '不使用' }, { value: 'semantic', label: '本地模型', note: '未下载' }, { heading: '向量模型' }, { value: 'm7', label: '按意思找' },
    ]);
    expect(featureOptions(ai({}), 'semanticSearch', '')).toEqual([{ value: '', label: '不使用' }, { value: 'semantic', label: '本地模型' }]);
    expect(JSON.stringify(featureOptions(all, 'translate', ''))).not.toContain('m7');
    expect([nameOf(all, 'semantic'), nameOf(all, 'm7')]).toEqual(['本地模型', '按意思找']);
  });

  it('登录好的 ChatGPT 排在本机 AI 工具那一段最前面；一个命令行工具都没有也出这一段', () => {
    // 防：ChatGPT 单出一段，或者没装命令行工具时它没有小标题、看着像接口模型
    const chatgpt = { value: 'chatgpt', label: 'ChatGPT' };
    const claude = { value: 'claude', label: 'Claude Code' };
    expect(featureOptions(ai({ local: [tool({})] }), 'translate', '', chatgpt).slice(1, 4)).toEqual([{ heading: '本机 AI 工具' }, chatgpt, claude]);
    expect(featureOptions(ai({}), 'translate', '', chatgpt).slice(1, 3)).toEqual([{ heading: '本机 AI 工具' }, chatgpt]);
  });

  it('功能分到的本机 AI 工具用不了时，那一行下面说为什么；名字接口模型、本机工具的都认', () => {
    // 防：分给了没登录的工具，翻译不了却看不出原因
    const all = ai({ local: [tool({}), agyOut], uses: { translate: 'agy' } });
    expect(featureProblem(all, 'agy')).toBe('Antigravity 还没登录：在终端里运行 agy 登录');
    expect(featureProblem(all, 'claude')).toBeNull();
    expect([nameOf(all, 'm1'), nameOf(all, 'agy'), nameOf(all, undefined)]).toEqual(['Gemini 轻量', 'Antigravity', null]);
  });
});
