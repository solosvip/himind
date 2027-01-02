// 功能分配里列哪几样功能（第 1 段第 22 张工单）：名字、一句话说它干什么、还没选模型时怎么说。
// 外文翻译（第 23 张工单）、整理视频文字（视频转文字第 05 张）、快速决策（快速决策和技能第 10 张，真开始判断在第 12 张）、GitHub 项目介绍、
// 重做封面（GitHub这条线第 08、09 张）、整理提示词（提示词第 01 张）、助手、每日检查（助手第 05、09 张）、语义搜索（待定第 303 张）；以后整理公众号、生成阅读页面、编译知识库跟各自的工单加一行（后台的 AIModelAPI.Feature 也加一样）。
import { LOCAL_PICTURES_ID, LOCAL_VECTORS_ID, MAC_PICTURES_ID, type AIFeature, type AIModels, type LocalModel } from '../../bridge';

export const FEATURES: readonly { key: AIFeature; name: string; desc: string; unset: string }[] = [
  { key: 'assistant', name: '助手', desc: '在底部的框中提问或提出要求，由它查找、撰写、整理知识库或代为操作', unset: '未选择模型，只能搜索，无法提问或整理知识库' },
  { key: 'semanticSearch', name: '语义搜索', desc: '按含义搜索文字，图片和视频画面需使用本地模型才能搜索', unset: '未选择模型，只能按关键词搜索' },
  { key: 'dailyCheck', name: '每日检查', desc: '检查新存的内容，列出可能有误的，确认后才修改', unset: '未选择模型，不会检查新存的内容' },
  { key: 'translate', name: '翻译', desc: '将外文内容译为中文', unset: '未选择模型，无法翻译' },
  {
    key: 'readPictures',
    name: '识别图片文字',
    desc: '图片会发送给所选模型识别，每张约需几秒',
    unset: '未选择，无法识别和搜索图片中的文字',
  },
  {
    key: 'tidyTranscript',
    name: '校对',
    desc: '为文字稿添加标点和分段，更正识别错误',
    unset: '未选择模型，文字稿不会校对',
  },
  {
    key: 'quickDecide',
    name: '自动归类',
    desc: '按内容将收藏放进合适的分类',
    unset: '未选择模型，新收藏不会自动归类',
  },
  { key: 'knowledgeSplit', name: '知识库拆解', desc: '重新拆解，或其他 AI 将收藏拆进知识库时使用', unset: '未选择模型，无法拆解' },
  {
    key: 'knowledgeSettle',
    name: '知识树沉淀',
    desc: '将收藏中的说法核对后写进知识树',
    unset: '未选择模型，内容不会写进知识树',
  },
  {
    key: 'promptGather',
    name: '整理提示词',
    desc: '找出收藏中可直接复制的提示词，单独保存',
    unset: '未选择模型，无法整理提示词',
  },
  {
    key: 'projectIntro',
    name: 'GitHub 项目介绍',
    desc: '将项目发送给所选模型，生成中文介绍并归类',
    unset: '未选择模型，项目仅显示原有的简介',
  },
  { key: 'projectCover', name: '重做封面', desc: '在 GitHub 项目中点击「重做封面」时，生成一张新封面', unset: '未选择模型，无法重做封面' },
];

/** 识别图片文字选了本机下载的小模型，还没下好的说下到哪、这会儿用什么 */
function localPictures(model: Pick<LocalModel, 'state' | 'progress'> | undefined): string {
  if (!model || model.state === 'ready') return '在本机识别，比 Mac 自带的更准确，图片不会上传';
  const how = { none: '尚未下载', downloading: `正在下载 ${model.progress}%`, paused: `下载已暂停 ${model.progress}%`, failed: '下载失败' }[model.state];
  return `PP-OCRv6 ${how}，完成前使用 Mac 自带的识别`;
}

/** 选好了模型的一行写什么；选的这个有做不到的，换成说清楚的那一句。pictures 是本机下载的那个认字模型下到哪了 */
export function chosenDesc({ key, desc }: Pick<(typeof FEATURES)[number], 'key' | 'desc'>,
  ai: AIModels, pictures?: Pick<LocalModel, 'state' | 'progress'>): string {
  const id = ai.uses[key];
  if (id === MAC_PICTURES_ID) return '使用 macOS 自带的文字识别，无需下载，图片不会上传';
  if (id === LOCAL_PICTURES_ID) return localPictures(pictures);
  if (id === LOCAL_VECTORS_ID) return '在本机按含义搜索文字、图片和视频画面';
  if (key === 'quickDecide' && !ai.models.find((one) => one.id === id)?.format) return '按内容将收藏放进合适的分类，准确度不如专门的决策模型';
  // 认里面有没有提示词，和归类是同一次提问
  if (key === 'promptGather' && !ai.uses.quickDecide) return '未选择自动归类的模型，新收藏中的提示词不会自动识别';
  return desc;
}

/** 这个模型用在哪几样功能（照上面的顺序） */
export const usedBy = (ai: AIModels, id: string): string[] => FEATURES.filter((feature) => ai.uses[feature.key] === id).map((feature) => feature.name);
