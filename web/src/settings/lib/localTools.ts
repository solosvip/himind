// 设置「AI 功能」里本机 AI 工具写什么（本机 AI 工具第 03、04、07、10 张）：每行下面那句；功能分配的下拉框分段（本机 AI 工具、接口模型），
// 分给本机工具时第二个框列它的哪些模型；功能分到的工具用不了时那一行怎么说。
import { CHATGPT_ID, LOCAL_PICTURES_ID, LOCAL_VECTORS_ID, MAC_PICTURES_ID,
  type AIFeature, type AILocalState, type AILocalTool, type AIModels } from '../../bridge';
import type { SelectHeading, SelectOption } from '../../parts';
import { usedBy } from './aiFeatures';

/** 语义搜索用本机下载的那个模型时，下拉框里、提示条里叫什么 */
const LOCAL_VECTORS = '本地模型';
/** 识别图片文字用的本机那两样叫什么 */
const MAC_PICTURES = 'Mac 自带', LOCAL_PICTURES = 'PP-OCRv6';
/** 能找出来的有哪几家（「重新查找」那一行写给用户看；后台的名单在 LocalToolCatalog） */
export const SUPPORTED = 'Claude Code、Antigravity';
/** 还在找的那几秒：「重新查找」那一行、一个能用的都没有时功能分配每一行都写它 */
export const SEARCHING = '正在查找本机的 AI 工具';

/** 用不了时下拉框里那一项右边的短话（「还没登录」）；收着的框里只写名字，原因写在功能那一行下面 */
const SHORT: Record<Exclude<AILocalState, 'ready'>, string> = {
  missing: '找不到了',
  not_logged_in: '还没登录',
  too_old: '版本太旧',
  not_official: '不是官方原版',
  broken: '无法使用',
};

/** 一行下面那句：能用的写用的是什么订阅、用在哪；用不了的写原因和怎么办；找不到了的写找不到了、用在哪 */
export function localDesc(ai: AIModels, tool: AILocalTool) {
  const uses = usedBy(ai, tool.id);
  const used = uses.length ? `用于${uses.join('、')}` : '未分配功能';
  return tool.state === 'ready' || tool.state === 'missing' ? `${tool.note} · ${used}` : tool.note;
}

/** 这个功能分给的本机 AI 工具（分给接口模型的、没分的回 undefined；编号撞了先认接口模型，和后台一样） */
export function toolFor(ai: AIModels, id: string | undefined): AILocalTool | undefined {
  if (!id || ai.models.some((one) => one.id === id)) return undefined;
  return ai.local.find((one) => one.id === id);
}

/** 功能那一行第二个框，用这个工具的哪个模型：默认模型，再是读到的名单；选过名单里没有的（名单不全）照样列在最前面 */
export function modelOptions(tool: AILocalTool, chosen: string | undefined): SelectOption<string>[] {
  const listed = tool.models.some((one) => one.id === chosen);
  return [
    { value: '', label: '默认模型' },
    ...(chosen && !listed ? [{ value: chosen, label: chosen }] : []),
    ...tool.models.map((one) => ({ value: one.id, label: one.name })),
  ];
}

/** 功能分配的下拉框：不使用，再分几段——快速决策的先列决策模型（只有它能用），别的功能不列；
 * 本机 AI 工具（最前面是 ChatGPT，account 是 chatgptOption 给的；再是能用的命令行工具，加上这个功能正用着、眼下用不了的那个）、接口模型；哪段一个都没有就不出那段。
 * 识别图片文字多一段「本机识别」排在最前面（own 是那个小模型的短话，「需下载 0.3 GB」）；
 * 重做封面只能用图片生成模型，只列它们；语义搜索只能用本地模型（own 是它这会儿用不了的短话，「未下载」）和向量模型 */
export function featureOptions(
  ai: AIModels,
  feature: AIFeature,
  chosen: string,
  account: SelectOption<string> | null = null,
  own?: string,
): (SelectOption<string> | SelectHeading)[] {
  const named = (list: AIModels['models']) => list.map((model) => ({ value: model.id, label: model.name }));
  if (feature === 'projectCover') return [{ value: '', label: '不使用' }, ...named(ai.models.filter((model) => model.image))];
  if (feature === 'semanticSearch') {
    const vectors = named(ai.models.filter((model) => model.embedding));
    return [
      { value: '', label: '不使用' },
      { value: LOCAL_VECTORS_ID, label: LOCAL_VECTORS, ...(own && { note: own }) },
      ...(vectors.length ? [{ heading: '向量模型' }, ...vectors] : []),
    ];
  }
  const local = ai.local
    .filter((tool) => tool.state === 'ready' || tool.id === chosen)
    .map((tool) => ({ value: tool.id, label: tool.name, ...(tool.state === 'ready' ? {} : { note: SHORT[tool.state] }) }));
  const tools = account ? [account, ...local] : local;
  const deciders = feature === 'quickDecide' ? ai.models.filter((model) => model.format) : [];
  const pictures = feature === 'readPictures'
    ? [{ value: MAC_PICTURES_ID, label: MAC_PICTURES }, { value: LOCAL_PICTURES_ID, label: LOCAL_PICTURES, ...(own && { note: own }) }] : [];
  const models = ai.models.filter((model) => !model.format && !model.image && !model.embedding);
  return [
    { value: '', label: '不使用' },
    ...(pictures.length ? [{ heading: '本机识别' }, ...pictures] : []),
    ...(deciders.length ? [{ heading: '决策模型' }, ...named(deciders)] : []),
    ...(tools.length ? [{ heading: '本机 AI 工具' }, ...tools] : []),
    ...(models.length ? [{ heading: '接口模型' }, ...named(models)] : []),
  ];
}

const FIXED: Readonly<Record<string, string>> = { [CHATGPT_ID]: 'ChatGPT', [LOCAL_VECTORS_ID]: LOCAL_VECTORS,
  [MAC_PICTURES_ID]: MAC_PICTURES, [LOCAL_PICTURES_ID]: LOCAL_PICTURES };

/** 这个功能分到的那一个叫什么（接口模型的名字、本机 AI 工具的名字、ChatGPT、本地模型）；没分是 null */
export const nameOf = (ai: AIModels, id: string | undefined) =>
  (id && (ai.models.find((one) => one.id === id)?.name ?? ai.local.find((one) => one.id === id)?.name ?? FIXED[id])) || null;

/** 分到的本机 AI 工具眼下用不了：功能那一行下面说为什么（「Antigravity 还没登录：在终端里运行 agy 登录」） */
export function featureProblem(ai: AIModels, id: string | undefined) {
  const tool = ai.local.find((one) => one.id === id);
  return tool && tool.state !== 'ready' ? `${tool.name} ${tool.note}` : null;
}
