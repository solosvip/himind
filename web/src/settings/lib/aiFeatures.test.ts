import { describe, expect, it } from 'vitest';
import { AI_FEATURES, type AIModels } from '../../bridge';
import { chosenDesc, FEATURES } from './aiFeatures';

describe('功能分配里列哪几样', () => {
  it('后台认的每一样都有一行，一样只一行（防：加了功能却没处给它选模型）', () => {
    expect(FEATURES.map((feature) => feature.key)).toEqual([...AI_FEATURES]);
  });

  it('知识库的两样跟着知识库藏着，别的一直露着', () => {
    expect(FEATURES.filter((feature) => feature.later).map((feature) => feature.name)).toEqual(['知识库拆解', '知识树沉淀']);
  });

  it('选的这个有做不到的，那一行说清楚：沉淀只有 Claude Code 能上网查证，归类用决策模型才最准', () => {
    const model = { name: '编的模型', url: 'https://openrouter.ai/api/v1', model: '', hasKey: true };
    const ai: AIModels = {
      models: [{ ...model, id: 'm1' }, { ...model, id: 'm2', format: 'google' }],
      uses: {}, toolModels: {}, local: [], searching: false, looked: [], toAgree: [],
    };
    const desc = (key: string, id: string) => chosenDesc(FEATURES.find((one) => one.key === key)!, { ...ai, uses: { [key]: id } });
    expect(desc('knowledgeSettle', 'claude')).toBe('将提取的内容归入知识树，并上网查证');
    expect(desc('knowledgeSettle', 'm1')).toBe('将提取的内容归入知识树，仅 Claude Code 能上网查证');
    expect(desc('knowledgeSplit', 'm1')).toBe('按拆解方向，从收藏中提取内容');
    expect(desc('quickDecide', 'm1')).toContain('准确度不如专门的决策模型');
    expect(desc('quickDecide', 'm2')).toBe('新收藏自动归类，有把握的才放进分类');
  });
});
