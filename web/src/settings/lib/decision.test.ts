// 决策模型的添加窗口和同意那一句（快速决策和技能第 10 张）
import { describe, expect, it } from 'vitest';
import type { AIModels } from '../../bridge';
import { agreement, checkAgreement, fillFor, formatOf, reasonAgreement, SERVICE_OPTIONS, serviceOf, urlHint } from './decision';
import { featureOptions } from './localTools';

const ai: AIModels = {
  models: [
    { id: 'm1', name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'g', hasKey: true },
    { id: 'm2', name: '百炼', url: 'https://ws-1.cn-beijing.maas.aliyuncs.com/compatible-mode/v1', model: 'decision-model', hasKey: true, format: 'typesafe' },
  ],
  uses: {},
  toolModels: {},
  efforts: {},
  local: [{ id: 'claude', name: 'Claude Code', state: 'ready', note: '', version: null, path: '/x', models: [] }],
  searching: false,
  looked: [],
  toAgree: ['m1', 'm2', 'claude', 'chatgpt'], toAgreeChecks: [],
};
const values = SERVICE_OPTIONS.flatMap((one) => ('value' in one ? [one.value] : []));

describe('决策模型', () => {
  it('服务商：选了一家自动填地址、模型名、写法；再编辑时认得出是它；别家的只选格式，不动已经填的', () => {
    // 防：选了百炼却照谷歌的写法问，或者编辑时「服务商」空着、存一下把写法弄丢
    for (const service of values) {
      const format = formatOf(service);
      expect(format, service).toBeDefined();
      const filled = fillFor(service);
      if (service.startsWith('as:')) expect(filled).toBeNull();
      else expect(serviceOf({ url: filled!.url, format })).toBe(service);
    }
    expect(formatOf('')).toBeUndefined();
    expect(serviceOf({ url: 'https://openrouter.ai/api/v1', format: 'typesafe' })).toBe('as:typesafe');
    expect(serviceOf({ url: 'http://127.0.0.1:8789/v1', format: 'openai' })).toBe('as:openai');
  });

  it('地址里还有一段没换成自己的：写怎么换；换好了不写', () => {
    expect(urlHint(fillFor('aliyun')!.url)).toContain('{WorkspaceId}');
    expect(urlHint('https://ws-1.cn-beijing.maas.aliyuncs.com/compatible-mode/v1')).toBeNull();
  });

  it('同意那一句写的是发给谁：模型写服务商，本机 AI 工具、ChatGPT 写名字', () => {
    // 防：弹出来写着一串编号，看不出发给谁
    const who = ['m1', 'm2', 'claude', 'chatgpt'].map((id) => /「(.*)」/.exec(agreement(ai, id).title)?.[1]);
    expect(who).toEqual(['OpenRouter', '阿里云百炼', 'Claude Code', 'ChatGPT']);
  });

  it('两句都写明挑拆解方向也会发，不说不发以前的收藏（防：以前的收藏点「存到知识库」也会发过去，写着不发）', () => {
    const said = agreement(ai, 'm1');
    expect(said.facts!.map(([name, value]) => `${name}｜${value}`)).toEqual([
      '发送｜标题、正文、文字稿、图片中的文字', '一同发送｜分类的名称和说明、收藏原因的名称、拆解方向的说明', '不发送｜图片、视频',
    ]);
    expect(said.title).toBe('允许将收藏发送给「OpenRouter」？');
    expect(said.detail).toContain('点「存到知识库」时，用这条收藏的开头（最多 4000 字）');
    expect(reasonAgreement(ai, 'm1').facts!.at(-1)).toEqual(['不发送', '图片、视频']);
  });

  it('每日检查另有一份：多发知识库里的句子，写得出来（防：照自动归类那句同意的，多发了没说）', () => {
    const said = checkAgreement(ai, 'm1');
    expect(said.title).toBe('允许将新存的内容发送给「OpenRouter」？');
    expect(said.facts![0]![1]).toContain('知识库新写的句子和对应的原文片段');
    expect(said.detail).toContain('选择后先检查最近 24 小时新增的内容');
    expect(said.detail).toContain('没有新增时不发送');
  });

  it('那句里写着也会识别提示词（防：拿去多做一件事，同意时没说）', () => {
    expect(agreement(ai, 'm1').detail).toContain('存入新收藏后自动归类、填写收藏原因、识别提示词；');
  });

  it('决策模型只在快速决策的下拉框里，排在最前面；翻译里没有', () => {
    const headings = (feature: 'translate' | 'quickDecide') => featureOptions(ai, feature, '').flatMap((one) => ('heading' in one ? [one.heading] : []));
    expect(headings('quickDecide')).toEqual(['决策模型', '本机 AI 工具', '接口模型']);
    expect(headings('translate')).toEqual(['本机 AI 工具', '接口模型']);
    expect(featureOptions(ai, 'translate', '')).not.toContainEqual({ value: 'm2', label: '百炼' });
  });

  it('图片生成模型不在这两个下拉框里（防：选它翻译，一句话也翻不出来）', () => {
    const drawer = { id: 'm9', name: '画封面', url: 'https://api.openai.com/v1', model: 'gpt-image-2', hasKey: true, image: {} };
    const more = { ...ai, models: [...ai.models, drawer] };
    for (const feature of ['translate', 'quickDecide'] as const) expect(featureOptions(more, feature, '')).toEqual(featureOptions(ai, feature, ''));
  });
});
