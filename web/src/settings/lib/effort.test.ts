// 功能分配里的「思考深度」（本机 AI 工具第 12 张）：哪些功能出这个框、列哪几档、选了怎么存；Antigravity 拆成模型和深浅两个框、存的还是它原来的编号。
import { describe, expect, it } from 'vitest';
import type { AILocalTool, AIModels } from '../../bridge';
import { effortPick, families, familyModels } from './effort';

const agy: AILocalTool = {
  id: 'agy',
  name: 'Antigravity',
  state: 'ready',
  note: '用你登录的 Google 账号',
  version: '1.5.23',
  path: '/x/agy',
  models: [
    { id: 'gemini-4-neon-high', name: 'Gemini 4 Neon (High)' },
    { id: 'gemini-4-neon-low', name: 'Gemini 4 Neon (Low)' },
    { id: 'gemini-4-neon-medium', name: 'Gemini 4 Neon (Medium)' },
    { id: 'claude-sonnet-5-5-low', name: 'Claude Sonnet 5.5 (Low)' },
    { id: 'gpt-oss-240b', name: 'GPT-OSS 240B' },
  ],
};
const claude: AILocalTool = { ...agy, id: 'claude', name: 'Claude Code', models: [{ id: 'opus', name: 'opus' }] };
const online = { id: 'm1', name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'g', hasKey: true };
const ai = (over: Partial<AIModels>): AIModels => ({
  models: [online, { ...online, id: 'm2', format: 'google' }, { ...online, id: 'm3', image: {} }, { ...online, id: 'm4', embedding: true }],
  uses: {},
  toolModels: {},
  efforts: {},
  local: [claude, agy],
  searching: false,
  looked: [],
  toAgree: [], toAgreeChecks: [], toAgreePictures: [], toAgreeVectors: [], letters: null, toAgreeWords: null,
  ...over,
});
const labels = (over: Partial<AIModels>) => effortPick(ai(over), 'translate')?.options.map((one) => one.label);

describe('思考深度', () => {
  it('没分模型、决策模型、图片生成模型不出框；别的都有，默认排在最前', () => {
    // 防：用户选好了渠道和模型却找不到思考深度；没有这一项的也摆一个选了没用的框
    expect(labels({})).toBeUndefined();
    expect([labels({ uses: { translate: 'm2' } }), labels({ uses: { translate: 'm3' } }), labels({ uses: { semanticSearch: 'm4' } })])
      .toEqual([undefined, undefined, undefined]);
    expect(labels({ uses: { translate: 'claude' } })).toEqual(['默认', '低', '中', '高', '超高', '最高']);
    expect(labels({ uses: { translate: 'chatgpt' } })).toEqual(['默认', '低', '中', '高', '超高', '最高']);
    expect(labels({ uses: { translate: 'm1' } })).toEqual(['默认', '极低', '低', '中', '高', '超高', '最高']);
  });

  it('Claude Code 的默认写明是低；接口模型不一定收的几档写明「部分模型不支持」', () => {
    const notes = (id: string) => effortPick(ai({ uses: { translate: id } }), 'translate')?.options.map((one) => one.note);
    expect(notes('claude')).toEqual(['低', undefined, undefined, undefined, undefined, undefined]);
    expect(notes('m1')).toEqual([undefined, '部分模型不支持', undefined, undefined, undefined, '部分模型不支持', '部分模型不支持']);
  });

  it('选一档：原来选的模型一起带着；选回默认就不带这一档', () => {
    // 防：换了思考深度，选好的 opus 悄悄变回默认模型
    const pick = effortPick(ai({ uses: { translate: 'claude' }, toolModels: { translate: 'opus' }, efforts: { translate: 'high' } }), 'translate');
    expect(pick?.value).toBe('high');
    expect(pick?.choose('max')).toEqual({ toolModel: 'opus', effort: 'max' });
    expect(pick?.choose('')).toEqual({ toolModel: 'opus', effort: undefined });
  });

  it('Antigravity：同一个模型的几档并成一项，几档从浅到深', () => {
    expect(families(agy.models).map((one) => [one.name, one.efforts.map((level) => level.effort)])).toEqual([
      ['Gemini 4 Neon', ['low', 'medium', 'high']],
      ['Claude Sonnet 5.5', ['low']],
      ['GPT-OSS 240B', []],
    ]);
  });

  it('Antigravity 选模型：照原来那一档，没有那一档用中间的；没写深浅的照原样；名单里没有的照样列出来', () => {
    const names = familyModels(agy, 'gemini-4-neon-high');
    expect(names?.value).toBe('gemini-4-neon');
    expect(names?.options.map((one) => one.label)).toEqual(['默认模型', 'Gemini 4 Neon', 'Claude Sonnet 5.5', 'GPT-OSS 240B']);
    // 防：存成工具不认得的「gemini-4-neon」，问的时候报没有这个模型
    expect(familyModels(agy, undefined)?.choose('gemini-4-neon')).toBe('gemini-4-neon-medium');
    expect(names?.choose('claude-sonnet-5-5')).toBe('claude-sonnet-5-5-low');
    expect(names?.choose('gpt-oss-240b')).toBe('gpt-oss-240b');
    expect(names?.choose('')).toBe('');
    expect(familyModels(agy, 'gemini-3-old')?.options[1]).toEqual({ value: 'gemini-3-old', label: 'gemini-3-old' });
    expect(familyModels(claude, 'opus')).toBeNull();
  });

  it('Antigravity 选深浅：换成同一个模型的那一档，不另写思考深度；用默认模型、模型没分深浅时只有默认', () => {
    const at = (model?: string) => effortPick(ai({ uses: { translate: 'agy' }, toolModels: model ? { translate: model } : {} }), 'translate');
    const pick = at('gemini-4-neon-high');
    expect(pick?.options.find((one) => one.value === pick.value)?.label).toBe('高');
    expect(pick?.options.map((one) => one.label)).toEqual(['低', '中', '高']);
    expect(pick?.choose('gemini-4-neon-low')).toEqual({ toolModel: 'gemini-4-neon-low' });
    expect([at()?.options, at('gpt-oss-240b')?.options]).toEqual([[{ value: '', label: '默认' }], [{ value: '', label: '默认' }]]);
  });
});
