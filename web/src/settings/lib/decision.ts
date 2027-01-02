// 决策模型（快速决策和技能第 10 张）：添加时「服务商」那一格选哪家、选了自动填什么；选给快速决策以前弹的那一句同意里写发给谁、发什么。
// 地址和模型名照各家官方文档（2026-12-14，.scratch/快速决策和技能/调研/决策模型.md）；himind 不替用户定用哪家，照名字的拼音排，不预先选中。
import { CHATGPT_ID, type AIModel, type AIModels, type DecisionFormat } from '../../bridge';
import type { ConfirmOptions, SelectHeading, SelectOption } from '../../parts';
import { nameOf } from './localTools';
import { providerOf } from './provider';

interface Service {
  label: string;
  format: DecisionFormat;
  url: string;
  model: string;
  /** 是不是这一家的地址 */
  host: RegExp;
}

const SERVICES: Readonly<Record<string, Service>> = {
  aliyun: {
    label: '阿里云百炼',
    format: 'typesafe',
    url: 'https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com/compatible-mode/v1',
    model: 'decision-model',
    host: /\.maas\.aliyuncs\.com/i,
  },
  google: {
    label: 'Google',
    format: 'google',
    url: 'https://generativelanguage.googleapis.com/v1beta',
    model: 'gemini-decision-1',
    host: /\/\/generativelanguage\.googleapis\.com/i,
  },
  volcengine: {
    label: '火山方舟',
    format: 'typesafe',
    url: 'https://ark.cn-beijing.volces.com/api/v1',
    model: 'doubao-seed-2-1-lite-260915',
    host: /\.volces\.com/i,
  },
  openai: { label: 'OpenAI', format: 'openai', url: 'https://api.openai.com/v1', model: 'gpt-6-luna', host: /\/\/api\.openai\.com/i },
  typesafe: { label: 'TypeSafe', format: 'typesafe', url: 'https://api.typesafe.ai/v1', model: 'jev-latest', host: /\/\/api\.typesafe\.ai/i },
};

/** 别家的服务：只选照哪一家的格式，地址和模型名自己填 */
const FORMATS: Readonly<Record<DecisionFormat, string>> = { typesafe: 'TypeSafe 格式', google: 'Google 格式', openai: 'OpenAI 格式' };

/** 「服务商」那一格里的值：有名字的一家，或者 as: 加格式；空的是还没选 */
export const SERVICE_OPTIONS: readonly (SelectOption<string> | SelectHeading)[] = [
  ...Object.entries(SERVICES).map(([value, { label }]) => ({ value, label })),
  { heading: '其他服务' },
  ...Object.entries(FORMATS).map(([format, label]) => ({ value: `as:${format}`, label })),
];

const formatOnly = (service: string) => (Object.keys(FORMATS) as DecisionFormat[]).find((one) => service === `as:${one}`);

/** 选的这一项照哪一家的格式问；还没选是 undefined */
export const formatOf = (service: string): DecisionFormat | undefined => SERVICES[service]?.format ?? formatOnly(service);

/** 选了一家：地址和模型名换成它的；选「其他服务」的不动已经填的 */
export function fillFor(service: string): { url: string; model: string } | null {
  const known = SERVICES[service];
  return known ? { url: known.url, model: known.model } : null;
}

/** 编辑时「服务商」那一格选着哪个：地址认得出又是它的格式就是它，认不出写格式 */
export function serviceOf({ url, format }: Pick<AIModel, 'url' | 'format'>): string {
  const known = Object.entries(SERVICES).find(([, one]) => one.format === format && one.host.test(url));
  return known?.[0] ?? (format ? `as:${format}` : '');
}

/** 地址里还有一段要换成用户自己的（阿里云百炼的 {WorkspaceId}）：表单下面说怎么换；没有是 null */
export function urlHint(url: string): string | null {
  const blank = /\{[^}]*\}/.exec(url)?.[0];
  return blank ? `请将接口地址中的 ${blank} 换成你的业务空间 ID，可在阿里云百炼控制台中查看` : null;
}

/** 发给谁：网上的模型写服务商，别的写名字（尚未归类顶上「查找」那一行也照它写，第 15 张） */
export function recipientOf(ai: AIModels, id: string): string {
  const model = ai.models.find((one) => one.id === id);
  return model ? providerOf(model.url) : id === CHATGPT_ID ? 'ChatGPT' : (nameOf(ai, id) ?? id);
}

// 其他 AI 把收藏拆进知识库时，会把那条发过去挑拆解方向，以前的收藏也算：下面两句都不写「不发送以前的收藏」。

/** 打开「AI 自动填写」收藏原因以前弹的那一句（第 14 张）：以前同意的只说了归类，多发原因的名称要另外同意 */
export function reasonAgreement(ai: AIModels, id: string): ConfirmOptions {
  return {
    title: `允许将收藏原因发送给「${recipientOf(ai, id)}」？`,
    facts: [
      ['新增发送', '收藏原因的名称'],
      ['照旧发送', '新收藏的标题、正文、文字稿'],
      ['不发送', '图片、视频'],
    ],
    detail: '存入新收藏后，AI 从你的原因中选择并填写，可随时停用。',
    confirmLabel: '允许并开启',
    tone: 'choice',
    initial: 'no',
  };
}

/** 选给快速决策以前弹的那一句（还没同意过发给这一家才弹） */
export function agreement(ai: AIModels, id: string): ConfirmOptions {
  return {
    title: `允许将收藏发送给「${recipientOf(ai, id)}」？`,
    facts: [
      ['发送', '标题、正文、文字稿、图片中的文字'],
      ['一同发送', '分类的名称和说明、收藏原因的名称、拆解方向的说明'],
      ['不发送', '图片、视频'],
    ],
    detail: '存入新收藏后自动归类、填写收藏原因、识别提示词；其他 AI 将收藏拆进知识库时，用这条收藏的开头（最多 4000 字）选出合适的拆解方向。可随时停用。',
    confirmLabel: '允许并使用',
    tone: 'choice',
    // 在填写窗口里按 ↩ 保存以后紧接着弹它：焦点停在「取消」上，多按一下 ↩ 不算同意
    initial: 'no',
  };
}

/** 选给每日检查以前弹的那一句（助手第 09 张）：多发知识库里的句子，和自动归类各问各的 */
export function checkAgreement(ai: AIModels, id: string): ConfirmOptions {
  return {
    title: `允许将新存的内容发送给「${recipientOf(ai, id)}」？`,
    facts: [
      ['发送', '新存的收藏、新整理的提示词、知识库新写的句子和对应的原文片段'],
      ['一同发送', '分类的名称和说明'],
      ['不发送', '图片、视频，和设为不给其他 AI 看的内容'],
    ],
    detail: '选择后先检查最近 24 小时新增的内容，以后每天晚上 9 点检查一次，只发送新增的，每次最多 240 条收藏、120 条提示词、120 句知识库内容；没有新增时不发送。可随时停用。',
    confirmLabel: '允许并使用',
    tone: 'choice',
    initial: 'no',
  };
}

/** 选给识别图片文字以前弹的那一句：别的几样都不发图，只有它发 */
export function pictureAgreement(ai: AIModels, id: string): ConfirmOptions {
  return {
    title: `允许将图片发送给「${recipientOf(ai, id)}」？`,
    facts: [
      ['发送', '收藏中的图片'],
      ['不发送', '视频，和设为不给其他 AI 看的内容'],
    ],
    detail: '存入新收藏后自动识别图片中的文字。以前的收藏不会自动识别，可随时停用。',
    confirmLabel: '允许并使用',
    tone: 'choice',
    initial: 'no',
  };
}

/** 归类时看图里的字以前弹的那一句（图片文字第 01 张）：以前同意的那句里没有这一样，要另外同意；现在选它时弹的那句已经写着 */
export function wordsAgreement(ai: AIModels, id: string): ConfirmOptions {
  return {
    title: `允许将图片中的文字发送给「${recipientOf(ai, id)}」？`,
    facts: [
      ['新增发送', '从图片中识别出的文字'],
      ['照旧发送', '新收藏的标题、正文、文字稿'],
      ['不发送', '图片、视频'],
    ],
    detail: '归类、填写收藏原因、识别提示词时一同参考，可随时停用。',
    confirmLabel: '允许',
    tone: 'choice',
    initial: 'no',
  };
}

/** 一大段字约多少：「约 86 万字」，不到一万的写到千 */
const lettersText = (count: number) => (count < 10_000 ? `约 ${Math.ceil(count / 1000) * 1000} 字` : `约 ${Math.round(count / 10_000)} 万字`);

/** 算一百万个字大约多少元：阿里云百炼 0.5、OpenAI 大的那个约 0.9、谷歌约 1.4（2026-12-31 照各家官网），取中间 */
const YUAN_PER_MILLION = 1;

/** 选给语义搜索以前弹的那一句（待定第 303 张）：别的几样只发新存的，它要把以前的全部收藏和知识库都发过去 */
export function vectorAgreement(ai: AIModels, id: string): ConfirmOptions {
  const all = ai.letters === null ? '' : `（${lettersText(ai.letters)}）`;
  const yuan = Math.round(((ai.letters ?? 0) / 1_000_000) * YUAN_PER_MILLION);
  return {
    title: `允许将全部收藏发送给「${recipientOf(ai, id)}」？`,
    facts: [
      ['发送', `全部收藏和知识库的文字${all}`],
      ['一同发送', '以后新存的内容、搜索时输入的文字'],
      ['不发送', '图片、视频，和设为不给其他 AI 看的内容'],
    ],
    detail: `允许后立即开始建立索引，接口费用${yuan < 1 ? '不到 1 元' : `约 ${yuan} 元`}，按每百万字 ${YUAN_PER_MILLION} 元估算，以实际账单为准。可随时停用。`,
    confirmLabel: '允许并使用',
    tone: 'choice',
    initial: 'no',
  };
}
