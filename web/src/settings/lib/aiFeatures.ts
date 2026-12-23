// 功能分配里列哪几样功能（第 1 段第 22 张工单）：名字、一句话说它干什么、还没选模型时怎么说。
// 外文翻译（第 23 张工单）、整理视频文字（视频转文字第 05 张）、快速决策（快速决策和技能第 10 张，真开始判断在第 12 张）；以后整理公众号、生成阅读页面、编译知识库跟各自的工单加一行（后台的 AIModelAPI.Feature 也加一样）。
import type { AIFeature, AIModels } from '../../bridge';

export const FEATURES: readonly { key: AIFeature; name: string; desc: string; unset: string }[] = [
  { key: 'translate', name: '翻译', desc: '将外文内容译为中文', unset: '未选择模型，无法翻译' },
  {
    key: 'tidyTranscript',
    name: '校对',
    desc: '为文字稿添加标点和分段，更正识别错误',
    unset: '未选择模型，文字稿不会校对',
  },
  {
    key: 'quickDecide',
    name: '自动归类',
    desc: '新收藏自动归类，有把握的才放进分类',
    unset: '未选择模型，新收藏不会自动归类',
  },
];

/** 这个模型用在哪几样功能（照上面的顺序） */
export const usedBy = (ai: AIModels, id: string): string[] => FEATURES.filter((feature) => ai.uses[feature.key] === id).map((feature) => feature.name);
