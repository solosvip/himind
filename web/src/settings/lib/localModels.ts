// 几个本地模型的说明（第 34 张工单，照新原型 设置.js 的 MODELS）：叫什么、一句话、打开前后差在哪、要下哪几样、多大、占多少内存。
// 这些是界面上的字，后台只说下到哪一步（localProtocol.ts 的 LocalModel，part 是正在下 parts 里的第几样）；
// 干活时约占多少内存照后台给的写（LocalModel.memory，内存统筹也照它算，本地模型统一管理第 03 张）。
// 语义搜索的几样大小是 实验/外壳验证 真装好以后量的（搜索第 04 张，按 1000 进位）：运行环境 0.1 GB、PyTorch 和库 1.0 GB、模型 4.3 GB。
// 本地语音识别的照 实验/转文字测评 装好的量（视频转文字第 03 张）：MLX 和库 0.5 GB、Qwen3-ASR 1.7B 8 位版 2.5 GB；运行环境和语义搜索共用一份。
// 图片文字识别的是 2027-01-02 装好量的：库 0.2 GB、模型两份一共 31 MB。
import { memorySize, sizeText } from '../../shared';
import type { LocalModel, ModelKey } from '../../bridge';

export interface ModelCopy {
  title: string;
  size: string;
  /** 干活时怎么说（「搜索时」），后面接后台给的约占多少内存 */
  working: string;
  /** 设置里那一行的一句话 */
  use: string;
  /** 「了解更多」最上面那一句（待定第 35 张第三块，方向二） */
  lead: string;
  /** 「了解更多」里的四格：每格一个短标题、一句说明，不放图标 */
  feats: [string, string][];
  /** 三个数字里「本机运行」下面那一句 */
  privacy: string;
  /** 平时占不占内存 */
  memory: string;
  /** 从哪下 */
  sources: string;
  /** 要下哪几样、各多大（照下载的先后） */
  parts: [string, string][];
  /** 100M 宽带大概几分钟 */
  mins: number;
  /** 删掉模型时还连带删什么（语义搜索：算好的语义索引，搜索第 05 张）：写进确认框和「了解更多」的说明 */
  removes?: string;
}

/** 本地语音识别用的模型（设置「视频转写」那一行也写它） */
export const ASR_MODEL = 'Qwen3-ASR 1.7B';
/** 转一分钟的视频要多久（视频转文字第 02 张在 M 系列 Mac 上量的：约 2.6～3 秒，一小时约 3 分钟） */
export const ASR_SPEED = '识别一小时的视频约需 3 分钟';

export const MODEL_COPY: Record<ModelKey, ModelCopy> = {
  semantic: {
    title: '语义搜索',
    size: '5.4 GB',
    working: '搜索时',
    memory: '使用时载入内存（约 3 秒），闲置 10 分钟后释放',
    sources: '魔搭社区（ModelScope）和国内的 PyPI 镜像，下载缓慢时自动切换下载源',
    use: '按含义搜索，可用中文搜索英文内容',
    lead: '用一句话描述，即可找到收藏过的内容。',
    feats: [
      ['按印象搜索', '例如「讲定价策略的那篇」'],
      ['跨语言搜索', '用中文找到英文原文'],
      ['搜索图片内容', '描述画面，找到对应的图片'],
      ['搜索视频语音', '找到视频中提到的内容'],
    ],
    privacy: '内容不上传',
    parts: [
      ['运行环境（Python）', '0.1 GB'],
      ['PyTorch 和模型所需的库', '1.0 GB'],
      ['Qwen3-VL-Embedding-2B 模型', '4.3 GB'],
    ],
    mins: 7,
    removes: '语义索引一并删除，重新下载后需为全部收藏重建索引',
  },
  asr: {
    title: '本地语音识别',
    size: '3.1 GB',
    working: '识别时',
    memory: '识别时载入内存（约 2 秒），闲置 10 分钟后释放',
    sources: '魔搭社区（ModelScope）和国内的 PyPI 镜像，下载缓慢时自动切换下载源',
    use: '将视频中的语音转换为文字，音频不会上传',
    lead: '在本机将视频中的语音转换为带时间戳的文字。',
    feats: [
      ['音频不上传', '识别过程均在本机完成'],
      ['无需付费', '不需要服务地址和密钥'],
      ['识别速度快', '一小时的视频约需 3 分钟'],
      ['支持多种语言', '包括中文、英文等几十种语言'],
    ],
    privacy: '音频不上传',
    parts: [
      ['运行环境（Python，与语义搜索共用）', '0.1 GB'],
      ['MLX 和语音识别所需的库', '0.5 GB'],
      [`${ASR_MODEL} 模型`, '2.5 GB'],
    ],
    mins: 4,
  },
  pictures: {
    title: '图片文字识别',
    size: '0.3 GB',
    working: '识别时',
    memory: '识别时载入内存（约 2 秒），闲置 5 分钟后释放',
    sources: '魔搭社区（ModelScope）和国内的 PyPI 镜像，下载缓慢时自动切换下载源',
    use: '识别图片中的文字，比 Mac 自带的更准确',
    lead: '在本机识别图片中的文字，用于搜索、复制和整理提示词。',
    feats: [
      ['图片不上传', '识别过程均在本机完成'],
      ['无需付费', '不需要服务地址和密钥'],
      ['小字不遗漏', '网址、代码和数字的识别更准确'],
      ['支持多种语言', '包括中文、英文、日文'],
    ],
    privacy: '图片不上传',
    parts: [
      ['运行环境（Python，与语义搜索共用）', '0.1 GB'],
      ['图片文字识别所需的库', '0.2 GB'],
      ['PP-OCRv6 模型', '31 MB'],
    ],
    mins: 1,
  },
};

/** 模型那一行的第二行小字：正在下哪一样，这一步下了多少、每秒多少、剩余多久（后台说了这一步的进度时；待定第 25 张，
 *  不然写总的百分之几）；停着的说停在哪；没下成的说为什么；别的时候是一句话说有什么用（由界面接「了解更多」） */
export function downloadText(model: LocalModel): string | null {
  const copy = MODEL_COPY[model.key];
  // 升级以后头一回用、照新的版本单补装库（本地模型统一管理第 02 张）：不写百分之几（要换几样库事先不知道，小改动一直写「1%」像卡住了），写清模型不用重下
  if (model.updating) {
    if (model.state === 'paused') return '组件更新已暂停 · 无需重新下载模型';
    if (model.state === 'failed') return `组件更新失败：${model.error ?? '原因未知'}`;
    if (model.state === 'downloading') return '正在更新组件 · 无需重新下载模型';
  }
  if (model.state === 'paused') return `下载已暂停 · ${model.progress}%`;
  if (model.state === 'failed') return `下载失败 · ${model.progress}%：${model.error ?? '原因未知'}`;
  if (model.state !== 'downloading') return null;
  const part = copy.parts[Math.min(model.part, copy.parts.length - 1)]![0];
  // 这一步自己的进度：运行环境只占总量的一点点，网慢时这一步下完也才 1%，只写总的百分之几分不出是慢还是停了（整条进度条照旧按总量走）
  const step = model.current;
  if (!step) return `正在下载 ${part} · ${model.progress}%`;
  const speed = step.speed === null ? '' : ` · ${sizeText(step.speed)}/秒`;
  const left = remaining(step.total - step.done, step.speed);
  return `正在下载 ${part} · ${sizeText(step.done)} / 约 ${sizeText(step.total)}${speed}${left ? ` · ${left}` : ''}`;
}

/** 照这一步还差多少、每秒多少估剩余多久；量不出速度、一点没涨时不估 */
function remaining(bytes: number, speed: number | null): string | null {
  if (!speed) return null;
  const seconds = Math.max(0, bytes) / speed;
  if (seconds < 60) return '剩余不到 1 分钟';
  const minutes = Math.ceil(seconds / 60);
  if (minutes < 60) return `剩余约 ${minutes} 分钟`;
  return `剩余约 ${Math.round((seconds / 3600) * 10) / 10} 小时`;
}

/** 「了解更多」中间那三个数字（数字在上、说明在下）：还没下完的说要下多大、多久；下好了说占多大、干活时占多少内存 */
export function modelStats(model: Pick<LocalModel, 'key' | 'state' | 'memory'>): [string, string][] {
  const copy = MODEL_COPY[model.key];
  const local: [string, string] = ['本机运行', copy.privacy];
  if (model.state === 'ready') return [[copy.size, '占用空间'], [memorySize(model.memory), `${copy.working}内存`], local];
  return [[copy.size, '需下载'], [`约 ${copy.mins} 分钟`, '下载用时'], local];
}

/** 「了解更多」收起来的「详细信息」：放在哪、从哪下、多久、内存、关掉和删除（要下的几样另列） */
export function modelDetails(model: Pick<LocalModel, 'key' | 'memory'>): [string, string][] {
  const copy = MODEL_COPY[model.key];
  return [
    ['存放位置', '资料库中的「模型」文件夹，与收藏分开存放'],
    ['下载来源', copy.sources],
    ['下载用时', `100 Mbps 宽带约 ${copy.mins} 分钟，中断后可继续下载`],
    ['内存', `${copy.working}约占 ${memorySize(model.memory)}；${copy.memory}；内存不足以同时运行两个本地模型时，依次运行`],
    ['关闭和删除', `关闭后模型保留，再次开启无需重新下载；删除可释放空间${copy.removes ? `，${copy.removes}` : ''}`],
  ];
}
