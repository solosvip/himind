import { describe, expect, it } from 'vitest';
import { AI_FEATURES, type AIModels } from '../../bridge';
import { chosenDesc, FEATURES } from './aiFeatures';

describe('功能分配里列哪几样', () => {
  it('后台认的每一样都有一行，一样只一行（防：加了功能却没处给它选模型）', () => {
    expect(FEATURES.map((feature) => feature.key)).toEqual([...AI_FEATURES]);
  });

  it('选的这个有做不到的，那一行说清楚：归类用决策模型才最准；沉淀选哪个都一样，写的是真做的几步（防：已经不上网了，还写着会上网查证）', () => {
    const model = { name: '编的模型', url: 'https://openrouter.ai/api/v1', model: '', hasKey: true };
    const ai: AIModels = {
      models: [{ ...model, id: 'm1' }, { ...model, id: 'm2', format: 'google' }],
      uses: {}, toolModels: {}, efforts: {}, local: [], searching: false, looked: [],
        toAgree: [], toAgreeChecks: [], toAgreePictures: [], toAgreeVectors: [], letters: null, toAgreeWords: null,
    };
    const desc = (key: string, id: string, more: AIModels['uses'] = {}) =>
      chosenDesc(FEATURES.find((one) => one.key === key)!, { ...ai, uses: { ...more, [key]: id } });
    for (const id of ['claude', 'm1']) expect(desc('knowledgeSettle', id)).toBe('将收藏中的说法核对后写进知识树');
    // 语义搜索：接口的只认字，画面得用本地模型
    expect(desc('semanticSearch', 'semantic')).toBe('在本机按含义搜索文字、图片和视频画面');
    expect(desc('semanticSearch', 'm1')).toContain('图片和视频画面需使用本地模型');
    expect(desc('knowledgeSplit', 'm1')).toBe('重新拆解，或其他 AI 将收藏拆进知识库时使用');
    expect(desc('quickDecide', 'm1')).toContain('准确度不如专门的决策模型');
    expect(desc('quickDecide', 'm2')).toBe('按内容将收藏放进合适的分类');
    // 认提示词和归类是同一次提问：没选自动归类的，写着「自动找出」就是假话
    expect(desc('promptGather', 'm1', { quickDecide: 'm2' })).toBe('找出收藏中可直接复制的提示词，单独保存');
    expect(desc('promptGather', 'm1')).toBe('未选择自动归类的模型，新收藏中的提示词不会自动识别');
  });
});
