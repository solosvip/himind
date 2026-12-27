// 视频转文字（视频转文字第 01 张，后台的 TranscribeAPI）：设置「视频转写」那一组、详情里点「转写」、每个视频转到哪了；
// 什么时候转（下载完马上转 / 自己点）和列表多选几条一起转是第 04 张；转完用 AI 模型整理、详情里点「校对」是第 05 张。
// 样例在 app/Tests/Samples/WindowMessages.json（transcripts、transcribeSettings、transcribeSettingsLocal、transcribeTested、transcribeTestFailed、transcribeQueued 和网页发的那几条），
// 三边照它核对。密钥只往后台送、从不回到网页（设置里只说钥匙串里有没有）。读不懂整条算读不懂，不半截显示。
import { isFields, onlyTrue } from './protocol';
import { parseTranslationProgress, type TranslationProgress } from './translationProgress';

export const TRANSCRIBE_SETTINGS_PATH = '/v1/transcribe/settings';
export const TRANSCRIBE_TEST_PATH = '/v1/transcribe/test';
export const TRANSCRIBE_START_PATH = '/v1/items/transcribe';
/** 几条一起转（第 04 张）：正文 { ids }，回 TranscribeQueued */
export const TRANSCRIBE_MANY_PATH = '/v1/items/transcribe/many';
/** 整理这个视频转好的文字（第 05 张）：正文 { id, file }，回 Transcript；没给「校对」分模型回 428（reason 是 unset） */
export const TRANSCRIBE_TIDY_PATH = '/v1/items/transcribe/tidy';
export const TRANSCRIBE_PATHS: readonly string[] = [TRANSCRIBE_SETTINGS_PATH, TRANSCRIBE_TEST_PATH, TRANSCRIBE_START_PATH, TRANSCRIBE_MANY_PATH, TRANSCRIBE_TIDY_PATH];
/** 接口地址、模型名、密钥最长多少（和后台一样） */
export const TRANSCRIBE_MAX_FIELD = 2000;
/** 服务没设好时后台回 428（和翻译没选模型一样），详情里按钮旁边写设置里回的 missing（老后台没写时写 TRANSCRIBE_UNSET） */
export const TRANSCRIBE_UNSET_STATUS = 428;
export const TRANSCRIBE_UNSET = '请先在设置中选择识别方式';

/** 用什么转：网上的语音识别服务、本机模型（第 03 张，设置「模型」里的本地语音识别） */
export const TRANSCRIBE_ENGINES = ['online', 'local'] as const;
export type TranscribeEngine = (typeof TRANSCRIBE_ENGINES)[number];

/** 什么时候转（第 04 张）：manual 我自己点了才转（默认），downloaded 下载完视频马上转 */
export const TRANSCRIBE_WHENS = ['manual', 'downloaded'] as const;
export type TranscribeWhen = (typeof TRANSCRIBE_WHENS)[number];

/** 转出的一段：从视频第几秒到第几秒、说了什么 */
export interface TranscriptSegment {
  start: number;
  end: number;
  text: string;
}

/** 整理到哪了（第 05 张）：排着、在整理、没整理成（error） */
export interface TranscriptTidying {
  state: 'queued' | 'running' | 'failed';
  error: string | null;
}

/** 一个视频转到哪了：排着、在转（progress 0～1）、转好了（segments）、没转成（error）。
 * 转好了的：整理好了带 tidied（一段一段用空行隔开），排着整理、在整理、没整理成写在 tidying；
 * 开着「外文的转完翻成中文」时排着翻、在翻、没翻成写在 translating（待定第 29 张），不在翻时没有 */
export interface Transcript {
  state: 'queued' | 'running' | 'done' | 'failed';
  progress: number;
  error: string | null;
  segments: TranscriptSegment[];
  tidied: string | null;
  tidying: TranscriptTidying | null;
  translating?: TranscriptTidying;
  /** 本机模型因为内存不够两个本地模型一起跑、排着在等谁做完（「建索引」）；不用等时没有。点「转写」的回话里是「现在开始要等谁」（弹提示条） */
  waitingFor?: string;
  /** 在转的这个先等本地语音识别照新的版本单补装库（himind 升级以后头一回用；本地模型统一管理第 02 张）；不是时没有 */
  updating?: true;
  /** 转好、整理好、翻好时用的哪个模型（待定第 29 张，卡片底下写着）；以前转好的没记过是 null */
  models: TranscriptModels | null;
  /** 翻成中文的（待定第 29 张，卡片里点「翻译」）；没翻过是 null */
  translation: TranscriptTranslation | null;
  /** 转出来的不是中文（后台照推文、长文同一个规矩判）：卡片里出「翻译」；中文的没有这一项 */
  foreign?: true;
  /** 正在翻、翻到一半停下时先给看的样子（没翻到的段是原文），和翻到几成；没在翻、翻完了没有这两项 */
  draft?: TranscriptTranslation;
  draftProgress?: TranslationProgress;
}

export interface TranscriptTranslation {
  /** 时间线每段一句，和 segments 一一对应（那段没字是空的） */
  segments: string[];
  /** 整理稿翻过的才有；翻好以后又重新整理过的是 null（再点「翻译」只补翻整理稿） */
  tidied: string | null;
}

export interface TranscriptModels {
  /** 谁转的：本机模型「Qwen3-ASR 1.7B（本机）」，网上的服务是模型名 */
  transcribed: string | null;
  /** 谁整理的：设置「AI 功能」里那个模型的名字 */
  tidied: string | null;
  /** 谁翻的：设置「AI 功能」里分给外文翻译的那个模型的名字 */
  translated: string | null;
}

export interface TranscribeSettings {
  /** 还没选是 null */
  engine: TranscribeEngine | null;
  url: string;
  model: string;
  /** 钥匙串里有没有密钥 */
  hasKey: boolean;
  /** 能转了没有（选了网上的、地址和模型名都填了，或者选了本机模型、本地语音识别下好了开着） */
  ready: boolean;
  /** 转不了时差什么（「本机模型还没下好：…」），后台说的原话；能转了是 null */
  missing: string | null;
  when: TranscribeWhen;
  /** 转完用 AI 模型整理（第 05 张） */
  tidy: boolean;
  /** 外文的转完翻成中文（待定第 29 张）：开着整理的整理完接着翻，关着的转完就翻 */
  translate: boolean;
}

/** 存设置：key 不写是密钥不动，写空是删掉；when、tidy、translate 不写不动（填服务的窗口不管它们） */
export interface TranscribeDraft {
  engine: TranscribeEngine | null;
  url: string;
  model: string;
  key?: string;
  when?: TranscribeWhen;
  tidy?: boolean;
  translate?: boolean;
}

/** 几条一起转：这几条里现在排着的视频几个（这回排上的，连本来就排着、在转的），转好了跳过的几个 */
export interface TranscribeQueued {
  queued: number;
  skipped: number;
  /** 本机模型因为内存不够、排上的要等谁做完（「建索引」，弹提示条）；不用等时没有 */
  waitingFor?: string;
}

/** 照填的试一下：key 不写用钥匙串里存着的 */
export interface TranscribeTrial {
  url: string;
  model: string;
  key?: string;
}

export interface TranscribeTested {
  ok: boolean;
  seconds: number;
  message: string;
  /** 看得出是哪一项不对的（设置里把它标红） */
  field: 'url' | 'model' | 'key' | null;
}

const isText = (value: unknown): value is string => typeof value === 'string';
const isSeconds = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value) && value >= 0;
const STATES = ['queued', 'running', 'done', 'failed'] as const;
const FIELDS = ['url', 'model', 'key'] as const;

function parseSegment(raw: unknown): TranscriptSegment | null {
  return isFields(raw) && isSeconds(raw.start) && isSeconds(raw.end) && isText(raw.text) ? { start: raw.start, end: raw.end, text: raw.text } : null;
}

const TIDY_STATES = ['queued', 'running', 'failed'] as const;

/** 整理到哪了：不在整理是 null；写了却读不懂回 undefined（整条算读不懂） */
function parseTidying(raw: unknown): TranscriptTidying | null | undefined {
  if (raw === undefined || raw === null) return null;
  if (!isFields(raw)) return undefined;
  const state = TIDY_STATES.find((one) => one === raw.state);
  const error = raw.error ?? null;
  return state && (error === null || isText(error)) ? { state, error } : undefined;
}

export function parseTranscript(raw: unknown): Transcript | null {
  if (!isFields(raw) || !isSeconds(raw.progress) || raw.progress > 1 || !Array.isArray(raw.segments)) return null;
  const state = STATES.find((one) => one === raw.state);
  const error = raw.error ?? null;
  const tidied = raw.tidied ?? null;
  const tidying = parseTidying(raw.tidying);
  const segments = raw.segments.map(parseSegment);
  if (!state || (error !== null && !isText(error)) || (tidied !== null && !isText(tidied)) || tidying === undefined) return null;
  if (segments.some((one) => one === null)) return null;
  const waiting = waitingFor(raw);
  const updating = onlyTrue(raw, 'updating');
  const models = parseModels(raw.models);
  const translation = parseTranslation(raw.translation);
  const foreign = onlyTrue(raw, 'foreign');
  const translating = parseTidying(raw.translating);
  const draft = parseTranslation(raw.draft);
  const draftProgress = parseTranslationProgress(raw.draft_progress);
  if (waiting === null || updating === null || models === undefined || translation === undefined || foreign === null) return null;
  if (translating === undefined || draft === undefined) return null;
  return { state, progress: raw.progress, error, segments: segments as TranscriptSegment[], tidied, tidying, models, translation, ...waiting, ...updating, ...foreign,
    ...(translating && { translating }), ...(draft && { draft }), ...(draftProgress && { draftProgress }) };
}

/** 后台记下的谁转的、谁整理的、谁翻的（待定第 29 张）：没记过是 null，写错了是 undefined */
function parseModels(raw: unknown): TranscriptModels | null | undefined {
  if (raw == null) return null;
  if (!isFields(raw)) return undefined;
  const [transcribed, tidied, translated] = [optionalText(raw.transcribed), optionalText(raw.tidied), optionalText(raw.translated)];
  if (transcribed === undefined || tidied === undefined || translated === undefined) return undefined;
  return { transcribed, tidied, translated };
}

/** 可以不写的一段字：没写是 null，写的不是字是 undefined */
const optionalText = (value: unknown): string | null | undefined => (value == null ? null : isText(value) ? value : undefined);

/** 翻成中文的（待定第 29 张）：没翻过是 null，写错了是 undefined */
function parseTranslation(raw: unknown): TranscriptTranslation | null | undefined {
  if (raw == null) return null;
  if (!isFields(raw) || !Array.isArray(raw.segments) || !raw.segments.every(isText)) return undefined;
  const tidied = optionalText(raw.tidied);
  return tidied === undefined ? undefined : { segments: raw.segments as string[], tidied };
}

/** 后台写的 waiting_for（在等谁做完）：没写是 {}，写错了是 null */
function waitingFor(raw: Record<string, unknown>): { waitingFor?: string } | null {
  if (raw.waiting_for == null) return {};
  return isText(raw.waiting_for) ? { waitingFor: raw.waiting_for } : null;
}

export function parseTranscribeSettings(body: unknown): TranscribeSettings | null {
  if (!isFields(body) || !isText(body.url) || !isText(body.model) || typeof body.has_key !== 'boolean' || typeof body.ready !== 'boolean') return null;
  const engine = body.engine ?? null;
  const known = TRANSCRIBE_ENGINES.find((one) => one === engine);
  const when = TRANSCRIBE_WHENS.find((one) => one === body.when);
  const missing = body.missing ?? null;
  if ((engine !== null && !known) || !when || typeof body.tidy !== 'boolean' || typeof body.translate !== 'boolean' || (missing !== null && !isText(missing))) return null;
  return { engine: known ?? null, url: body.url, model: body.model, hasKey: body.has_key, ready: body.ready, missing, when, tidy: body.tidy, translate: body.translate };
}

const isCount = (value: unknown): value is number => Number.isInteger(value) && (value as number) >= 0;

export function parseTranscribeQueued(body: unknown): TranscribeQueued | null {
  if (!isFields(body) || !isCount(body.queued) || !isCount(body.skipped)) return null;
  const waiting = waitingFor(body);
  return waiting && { queued: body.queued, skipped: body.skipped, ...waiting };
}

export function parseTranscribeTested(body: unknown): TranscribeTested | null {
  if (!isFields(body) || typeof body.ok !== 'boolean' || !isSeconds(body.seconds) || !isText(body.message)) return null;
  const field = body.field ?? null;
  const known = FIELDS.find((one) => one === field);
  if (field !== null && !known) return null;
  return { ok: body.ok, seconds: body.seconds, message: body.message, field: known ?? null };
}

/** 往后台送的正文：没写的不送 */
export const transcribeDraftBody = ({ engine, url, model, key, when, tidy, translate }: TranscribeDraft) => ({
  engine,
  url,
  model,
  ...(key !== undefined && { key }),
  ...(when !== undefined && { when }),
  ...(tidy !== undefined && { tidy }),
  ...(translate !== undefined && { translate }),
});
export const transcribeTrialBody = ({ url, model, key }: TranscribeTrial) => ({ url, model, ...(key !== undefined && { key }) });
/** tools：没有字幕的 YouTube 视频，用户答应了先下视频下载工具（YouTube这条线第 08 张；只有点「转写」带） */
export const transcribeStartBody = (id: number, file: string, tools?: boolean) => ({ id, file, ...(tools && { tools: true }) });
export const transcribeManyBody = (ids: readonly number[], tools?: boolean) => ({ ids: [...ids], ...(tools && { tools }) });

/** 时间戳：不到一小时 01:05，一小时以上 1:01:05（和 内容.md 里的一样） */
export function stamp(seconds: number): string {
  const total = Math.max(0, Math.floor(seconds));
  const [hours, minutes, rest] = [Math.floor(total / 3600), Math.floor((total % 3600) / 60), total % 60];
  const two = (n: number) => String(n).padStart(2, '0');
  return hours > 0 ? `${hours}:${two(minutes)}:${two(rest)}` : `${two(minutes)}:${two(rest)}`;
}
