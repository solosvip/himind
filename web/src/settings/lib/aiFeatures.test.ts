import { describe, expect, it } from 'vitest';
import { AI_FEATURES } from '../../bridge';
import { FEATURES } from './aiFeatures';

describe('功能分配里列哪几样', () => {
  it('后台认的每一样都有一行，一样只一行（防：加了功能却没处给它选模型）', () => {
    expect(FEATURES.map((feature) => feature.key)).toEqual([...AI_FEATURES]);
  });

  it('知识库的两样跟着知识库藏着，别的一直露着', () => {
    expect(FEATURES.filter((feature) => feature.later).map((feature) => feature.name)).toEqual(['知识库拆解', '知识树沉淀']);
  });
});
