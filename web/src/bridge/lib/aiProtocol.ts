// 设置「模型」用的几条路和回话的格式（第 1 段第 22 张工单），照后台的 app/Sources/Shared/AIModelAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 密钥只往后台送、从不回来：回话里只说钥匙串里有没有（hasKey）。字段名在线上用下划线，读进来换成网页这边的写法；有一处读不懂就整个算读不懂。
import { isCount, isFields } from './protocol';

/** 用订阅账号登录的（不是本机 AI 工具，也不是接口模型）：功能能分给它，用它的哪个模型跟着功能选（本机 AI 工具第 05 张，ChatGPT 订阅） */
export const CHATGPT_ID = 'chatgpt';
export const AI_ACCOUNT_IDS: readonly string[] = [CHATGPT_ID];

export const AI_MODELS_PATH = '/v1/ai/models';
export const AI_EDIT_PATH = '/v1/ai/models/edit';
export const AI_REMOVE_PATH = '/v1/ai/models/delete';
export const AI_USE_PATH = '/v1/ai/uses';
export const AI_TEST_PATH = '/v1/ai/test';
/** 叫后台找一遍本机 AI 工具（本机 AI 工具第 03 张）：正文 { deep }；读名单不会起一回找 */
export const AI_FIND_LOCAL_PATH = '/v1/ai/local/find';
/** 照填的画一张试试（GitHub这条线第 09 张）：真的画，按接口的价钱算钱 */
export const AI_DRAW_PATH = '/v1/ai/test/image';
/** 这几条都是 AI 模型的（外框照它转给后台，WindowAPI.forwarded 里也是这几条） */
export const AI_PATHS: readonly string[] = [
  AI_MODELS_PATH, AI_EDIT_PATH, AI_REMOVE_PATH, AI_USE_PATH, AI_TEST_PATH, AI_FIND_LOCAL_PATH, AI_DRAW_PATH,
];

/** 语义搜索分给本机下载的那个模型时写的编号（不在模型名单里；下没下好在 localProtocol） */
export const LOCAL_VECTORS_ID = 'semantic';
/** 识别图片文字不找模型时写的两个编号（都在本机，不在模型名单里）：Mac 自带的文字识别、本机下载的小模型 PP-OCRv6（下没下好在 localProtocol） */
export const MAC_PICTURES_ID = 'mac';
export const LOCAL_PICTURES_ID = 'pictures';
/** 哪样功能认哪几个不在名单里的编号 */
const OWN: Partial<Record<string, readonly string[]>> = { semanticSearch: [LOCAL_VECTORS_ID], readPictures: [MAC_PICTURES_ID, LOCAL_PICTURES_ID] };

/** 用得到模型的功能 */
export const AI_FEATURES = [
  'assistant', 'semanticSearch', 'dailyCheck', 'translate', 'readPictures', 'tidyTranscript', 'quickDecide', 'knowledgeSplit', 'knowledgeSettle',
  'promptGather', 'projectIntro', 'projectCover',
] as const;
export type AIFeature = (typeof AI_FEATURES)[number];

/** 思考深度：答以前想多深（本机 AI 工具第 12 张），从浅到深；没选的照各家自己的默认 */
export const AI_EFFORTS = ['minimal', 'low', 'medium', 'high', 'xhigh', 'max'] as const;
export type AIEffort = (typeof AI_EFFORTS)[number];

/** 决策模型照哪一家的写法问（快速决策和技能第 10 张）：阿里云百炼、火山方舟用的是 TypeSafe 那一套 */
export const DECISION_FORMATS = ['typesafe', 'google', 'openai'] as const;
export type DecisionFormat = (typeof DECISION_FORMATS)[number];

/** 名称最多几个字（和后台一样） */
export const AI_MAX_NAME = 40;
/** 一张图最贵写多少元（和后台一样） */
export const AI_MAX_PRICE = 1000;

/** 画图的模型多记的：画一张大约多少钱（元），没填的没有；最多同时画几张，没设过的没有（照 AI_PARALLEL） */
export interface AIDrawing {
  price?: number;
  parallel?: number;
}
/** 没设过时同时画几张、最多能设几张 */
export const AI_PARALLEL = 4;
export const AI_MAX_PARALLEL = 8;

export interface AIModel {
  id: string;
  name: string;
  /** 接口地址，比如 https://openrouter.ai/api/v1 */
  url: string;
  /** 模型名，比如 google/gemini-2.5-flash-lite */
  model: string;
  /** 钥匙串里有没有它的密钥 */
  hasKey: boolean;
  /** 决策模型照哪一家的写法问；接口模型没有。决策模型只能分给快速决策 */
  format?: DecisionFormat;
  /** 画图的模型才有；不能给要它回话的功能用 */
  image?: AIDrawing;
  /** 向量模型才有：一段字换成一串数，只能分给语义搜索 */
  embedding?: true;
}

/**
 * 本机 AI 工具能不能用：ready 能用；not_logged_in、too_old、not_official、broken 是装了但用不了（还没登录、版本太旧、不是官方原版、运行不了或查不了登录）；
 * missing 是找不到了：有功能分给它，上回找的时候没找到（卸掉了、挪走了），后台照样写一行（不算「装了但用不了」）
 */
export const AI_LOCAL_STATES = ['ready', 'not_logged_in', 'too_old', 'not_official', 'broken', 'missing'] as const;
export type AILocalState = (typeof AI_LOCAL_STATES)[number];

/** 本机 AI 工具（用户自己装好、登录好的 AI 命令行，后台自己找出来）：不能编辑、删除，随装随卸 */
export interface AILocalTool {
  /** 固定的编号：claude、agy（功能分配里填它） */
  id: string;
  /** Claude Code、Antigravity */
  name: string;
  state: AILocalState;
  /** 能用的写用的是什么（「用你的 Claude 订阅」）；用不了的写原因和怎么办 */
  note: string;
  /** 它报的版本；报不出来的是 null */
  version: string | null;
  /** 程序在哪（找不到了的是空的） */
  path: string;
  /** 从工具里读到的模型名单（能用的才有；功能分配里选用它的哪个模型，本机 AI 工具第 07 张）；空的只能选默认 */
  models: AIModelChoice[];
}

/** 本机 AI 工具里的一个模型：编号、叫什么 */
export interface AIModelChoice {
  id: string;
  name: string;
}

export interface AIModels {
  /** 照加进来的顺序 */
  models: AIModel[];
  /** 每个功能用哪个：网上模型的 id，或者本机 AI 工具、订阅账号（chatgpt）的编号；没分配的不写 */
  uses: Partial<Record<AIFeature, string>>;
  /** 分给本机 AI 工具的功能用它的哪个模型（工具里的编号：haiku、gemini-4-neon-high）；用它自己的默认的、分给网上模型的不写。
   * 模型跟着功能走（2026-12-04 用户定）：翻译用 haiku、校对用 opus 各选各的，选的时候走 use 带上 */
  toolModels: Partial<Record<AIFeature, string>>;
  /** 每个功能选的思考深度；用默认的不写 */
  efforts: Partial<Record<AIFeature, AIEffort>>;
  /** 上次找到的本机 AI 工具（能用的和装了但用不了的；没装的不写，可是有功能分给它的照样写一行 missing） */
  local: AILocalTool[];
  /** 后台正在找本机 AI 工具：找完再读一次名单就是新的 */
  searching: boolean;
  /** 上次找的时候每一步找了哪里（找不到时给用户复制） */
  looked: string[];
  /** 选给快速决策以前还要用户点一回同意的那几个的编号：新收藏的文字会发给它，发给的这一家还没同意过 */
  toAgree: string[];
  /** 选给每日检查以前要同意的：知识库里的句子也会发过去，另外问（助手第 09 张） */
  toAgreeChecks: string[];
  /** 选给语义搜索以前要同意的那几个向量模型：全部收藏和知识库的文字都会发过去（待定第 303 张） */
  toAgreeVectors: string[];
  /** 选给识别图片文字以前要同意的：新收藏的图片会发过去 */
  toAgreePictures: string[];
  /** 快速决策选的那个：以前同意的那句里没有图片中的文字，归类时先不看，再同意一回才看；不用问的是 null */
  toAgreeWords: string | null;
  /** 那一回大约发多少个字；没有要同意的是 null */
  letters: number | null;
}

/** 给功能选用哪个时另选的几样 */
export interface AIUseOptions {
  /** 用本机 AI 工具、订阅账号的哪个模型（不写、写空是它自己的默认） */
  toolModel?: string;
  /** 思考深度；不写是用默认 */
  effort?: AIEffort;
  /** 选给快速决策、每日检查、语义搜索，编号在 toAgree、toAgreeChecks、toAgreeVectors 里的，用户点了同意才写，不写后台不收 */
  agree?: boolean;
}

/** 加一个（不写 id）、改一个（写 id） */
export interface AIDraft {
  id?: string;
  name: string;
  url: string;
  model: string;
  /** 不写：密钥不动（新加的就是没有）；写了：换成它 */
  key?: string;
  /** 密钥照这个模型的抄一份（复制一份） */
  keyFrom?: string;
  /** 决策模型照哪一家的写法问（接口模型不写） */
  format?: DecisionFormat;
  /** 画图的模型才写 */
  image?: AIDrawing;
  /** 向量模型才写 */
  embedding?: true;
}

/** 照填的试一下：key 不写用 id 那个存着的 */
export interface AITrial {
  url: string;
  model: string;
  key?: string;
  id?: string;
  /** 试的是决策模型：照这一家的写法问两道是非题 */
  format?: DecisionFormat;
  /** 试的是向量模型：拿一句话算一回 */
  embedding?: true;
}

export interface AITested {
  ok: boolean;
  /** 从问出去到回话用了几秒 */
  seconds: number;
  /** 不通的原因（通的是空的） */
  message: string;
}

/** 试画的那张 */
export interface AIDrawn {
  ok: boolean;
  seconds: number;
  /** 没画成的原因（画成了是空的） */
  message: string;
  /** 缩小过的一份（data: 开头）；宽高是接口给的那张的 */
  picture: { src: string; width: number; height: number } | null;
}

const isText = (value: unknown): value is string => typeof value === 'string';
/** 没写、写 null、写了字都行 */
const isOptionalText = (value: unknown): value is string | null | undefined => value === undefined || value === null || isText(value);

/** 模型名单：没写是空的；写了就得每一项都有编号和名字（ChatGPT 的模型名单也照它读） */
export function parseChoices(raw: unknown): AIModelChoice[] | null {
  if (raw === undefined) return [];
  if (!Array.isArray(raw)) return null;
  const choices: AIModelChoice[] = [];
  for (const one of raw) {
    if (!isFields(one) || !isText(one.id) || !one.id || !isText(one.name)) return null;
    choices.push({ id: one.id, name: one.name });
  }
  return choices;
}

export function parseAIModels(body: unknown): AIModels | null {
  if (!isFields(body) || !Array.isArray(body.models) || !isFields(body.uses)) return null;
  if (!Array.isArray(body.local) || typeof body.searching !== 'boolean' || !Array.isArray(body.looked) || !body.looked.every(isText)) return null;
  const [toAgree, toAgreeChecks, toAgreeVectors, toAgreePictures] = [body.to_agree, body.to_agree_checks, body.to_agree_vectors, body.to_agree_pictures]
    .map((one) => (Array.isArray(one) && one.every(isText) ? one : null));
  if (!toAgree || !toAgreeChecks || !toAgreeVectors || !toAgreePictures || (body.letters !== undefined && !isCount(body.letters))) return null;
  if (!isOptionalText(body.to_agree_words)) return null;
  const local: AILocalTool[] = [];
  for (const raw of body.local) {
    const state = isFields(raw) ? AI_LOCAL_STATES.find((one) => one === raw.state) : undefined;
    if (!isFields(raw) || !state || !isText(raw.id) || !raw.id || !isText(raw.name) || !isText(raw.note) || !isText(raw.path)) return null;
    if (!isOptionalText(raw.version)) return null;
    const choices = parseChoices(raw.models);
    if (!choices) return null;
    const version = isText(raw.version) ? raw.version : null;
    local.push({ id: raw.id, name: raw.name, state, note: raw.note, version, path: raw.path, models: choices });
  }
  const models: AIModel[] = [];
  for (const raw of body.models) {
    if (!isFields(raw) || !isText(raw.id) || !raw.id || !isText(raw.name) || !isText(raw.url) || !isText(raw.model) || typeof raw.has_key !== 'boolean') return null;
    const format = DECISION_FORMATS.find((one) => one === raw.format);
    if (raw.format !== undefined && !format) return null;
    const image = raw.image === undefined ? undefined : parseDrawing(raw.image);
    if (image === null || (raw.embedding !== undefined && raw.embedding !== true)) return null;
    const kind = { ...(format && { format }), ...(image && { image }), ...(raw.embedding && { embedding: true as const }) };
    models.push({ id: raw.id, name: raw.name, url: raw.url, model: raw.model, hasKey: raw.has_key, ...kind });
  }
  const uses: AIModels['uses'] = {};
  for (const [feature, id] of Object.entries(body.uses)) {
    if (!isText(id)) return null;
    const own = OWN[feature]?.includes(id);
    if (!own && !models.some((one) => one.id === id) && !local.some((one) => one.id === id) && !AI_ACCOUNT_IDS.includes(id)) return null;
    // 后台以后多了功能（这一版的网页还不认）：先不管它
    const known = AI_FEATURES.find((one) => one === feature);
    if (known) uses[known] = id;
  }
  const toolModels = parseToolModels(body.tool_models, uses, local);
  if (!toolModels) return null;
  const efforts = parseEfforts(body.efforts, uses);
  if (!efforts) return null;
  const asks = { toAgree, toAgreeChecks, toAgreeVectors, toAgreePictures, toAgreeWords: body.to_agree_words ?? null, letters: body.letters ?? null };
  return { models, uses, toolModels, efforts, local, searching: body.searching, looked: body.looked, ...asks };
}

function parseDrawing(raw: unknown): AIDrawing | null {
  if (!isFields(raw)) return null;
  const { price, parallel } = raw;
  if (price !== undefined && !(typeof price === 'number' && price >= 0)) return null;
  if (parallel !== undefined && !(isCount(parallel) && parallel >= 1 && parallel <= AI_MAX_PARALLEL)) return null;
  return { ...(price !== undefined && { price }), ...(parallel !== undefined && { parallel }) };
}

/** 功能 → 用本机 AI 工具（或订阅账号）的哪个模型：没写的（老一点的后台）当成都用默认；不认得的功能、没分给它们的功能（后台不会这么写）不要；
 * 写得不对（不是字、空的）算读不懂 */
function parseToolModels(raw: unknown, uses: AIModels['uses'], local: AILocalTool[]): AIModels['toolModels'] | null {
  if (raw === undefined) return {};
  if (!isFields(raw)) return null;
  const toolModels: AIModels['toolModels'] = {};
  for (const [feature, model] of Object.entries(raw)) {
    if (!isText(model) || !model) return null;
    const known = AI_FEATURES.find((one) => one === feature);
    const id = known && uses[known];
    if (known && id && (local.some((one) => one.id === id) || AI_ACCOUNT_IDS.includes(id))) toolModels[known] = model;
  }
  return toolModels;
}

/** 功能 → 思考深度：没写的（老一点的后台）当成都用默认；不认得的功能、没分配的功能、这一版不认得的档不要；不是字的算读不懂 */
function parseEfforts(raw: unknown, uses: AIModels['uses']): AIModels['efforts'] | null {
  if (raw === undefined) return {};
  if (!isFields(raw)) return null;
  const efforts: AIModels['efforts'] = {};
  for (const [feature, effort] of Object.entries(raw)) {
    if (!isText(effort)) return null;
    const known = AI_FEATURES.find((one) => one === feature);
    const level = AI_EFFORTS.find((one) => one === effort);
    if (known && level && uses[known]) efforts[known] = level;
  }
  return efforts;
}

export function parseTested(body: unknown): AITested | null {
  if (!isFields(body) || typeof body.ok !== 'boolean' || typeof body.seconds !== 'number' || body.seconds < 0 || !isText(body.message)) return null;
  return { ok: body.ok, seconds: body.seconds, message: body.message };
}

export function parseDrawn(body: unknown): AIDrawn | null {
  const tested = parseTested(body);
  if (!tested || !isFields(body)) return null;
  const { picture } = body;
  if (picture === undefined) return tested.ok ? null : { ...tested, picture: null };
  if (!isFields(picture) || !isText(picture.src) || !picture.src.startsWith('data:image/')) return null;
  const { src, width, height } = picture;
  if (typeof width !== 'number' || typeof height !== 'number' || width <= 0 || height <= 0) return null;
  return { ...tested, picture: { src, width, height } };
}

/** 往后台送的正文：没写的不送（不写 key 是密钥不动） */
export function draftBody({ id, name, url, model, key, keyFrom, format, image, embedding }: AIDraft): Record<string, unknown> {
  return {
    ...(id !== undefined && { id }),
    name,
    url,
    model,
    ...(key !== undefined && { key }),
    ...(keyFrom !== undefined && { key_from: keyFrom }),
    ...(format && { format }),
    ...(image && { image }),
    ...(embedding && { embedding }),
  };
}

export function trialBody({ url, model, key, id, format, embedding }: AITrial): Record<string, unknown> {
  return { url, model, ...(key !== undefined && { key }), ...(id !== undefined && { id }), ...(format && { format }), ...(embedding && { embedding }) };
}
