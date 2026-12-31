// 提示词用的路和回话的格式（提示词第 01～13 张），照后台的 app/Sources/Shared/PromptAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 整份名单一次要来（以后变了只要那几条），没整理成的重试；把一条收藏里的提示词整理出来、整理到哪了；外文的翻成中文、翻到几成。
// 用户改的：标星、题目、分类、图、废纸篓、分类表，回话里带撤销编号的（Undoable）能撤。能换成哪几张图的格式在 promptPicturesProtocol.ts。
import type { ExportWire } from './exportProtocol';
import { parseMarked } from './markProtocol';
import { parsePictures, PROMPT_PICTURES_PATH, type PictureChoice, type PromptPictures } from './promptPicturesProtocol';
import { isCount, isFields, isInteger, parseTime } from './protocol';
import { parseSaved } from './saveProtocol';
import type { Result } from './shell';
import { parsePurged, undoable, type Undoable } from './trashProtocol';

export const PROMPTS_PATH = '/v1/prompts';
export const STAR_PROMPT_PATH = '/v1/prompts/star';
export const EDIT_PROMPT_PATH = '/v1/prompts/edit';
export const TRASH_PROMPTS_PATH = '/v1/prompts/trash';
export const PURGE_PROMPTS_PATH = '/v1/prompts/purge';
export const PROMPT_CATEGORIES_PATH = '/v1/prompts/categories';
export const RENAME_PROMPT_CATEGORY_PATH = '/v1/prompts/categories/rename';
export const REMOVE_PROMPT_CATEGORY_PATH = '/v1/prompts/categories/delete';
export const RETRY_PROMPTS_PATH = '/v1/prompts/retry';
export const GATHER_PATH = '/v1/prompts/gather';
export const GATHERING_PATH = '/v1/prompts/gathering';
export const TRANSLATE_PROMPT_PATH = '/v1/prompts/translate';
export const PROMPTS_PATHS = [
  PROMPTS_PATH, STAR_PROMPT_PATH, EDIT_PROMPT_PATH, TRASH_PROMPTS_PATH, PURGE_PROMPTS_PATH, PROMPT_CATEGORIES_PATH, RENAME_PROMPT_CATEGORY_PATH,
  REMOVE_PROMPT_CATEGORY_PATH, RETRY_PROMPTS_PATH, GATHER_PATH, GATHERING_PATH, TRANSLATE_PROMPT_PATH, PROMPT_PICTURES_PATH,
];
/** 题目最多几个字（后台的 PromptAPI.maxTitle） */
export const MAX_PROMPT_TITLE = 60;

/** waiting 排着；downloading 在等图片下到电脑上；finding 模型在找；done 做完了；failed 没成，等用户再点 */
const PHASES = ['waiting', 'downloading', 'finding', 'done', 'failed'] as const;
/** 拿去做什么，照页上的先后；web 是前端：让写代码的 AI 做出看得见的东西 */
export const PROMPT_KINDS = ['image', 'video', 'web', 'text'] as const;
export type PromptKind = (typeof PROMPT_KINDS)[number];
/** cover 是视频的封面，紧跟在它那段视频后面（没有视频的只有封面）；reference 是作者喂给 AI 的参考图 */
const ROLES = ['image', 'video', 'cover', 'reference'] as const;

/** 一条收藏的提示词整理到哪了 */
export interface Gathering {
  phase: (typeof PHASES)[number];
  /** 做完的：这一回整理出几条、另有几条没能对上原文（没存） */
  made: number;
  missed: number;
  /** 做完了、一条都没有：为什么 */
  none: string | null;
  /** 没成的、停在那儿等的：为什么。等的那种后面写明了还会自己再来 */
  problem: string | null;
}

export interface PromptCategory {
  id: number;
  kind: PromptKind;
  name: string;
  /** 「其他」：都放不下的归它，改不了名、删不掉 */
  rest: boolean;
  /** 用户自己建的：里面空着也列出来 */
  own: boolean;
}

/** 字里的一截：从 0 数的下标 */
export interface Span {
  at: number;
  length: number;
}

/** 从第几秒到第几秒，写的是字里的哪一截 */
export interface PromptSegment extends Span {
  start: number;
  end: number;
  /** 这几秒在演什么，一句中文；没有的是 null */
  line: string | null;
}

/** 中文的那份：作者自己给的，或者翻好的 */
export interface PromptChinese {
  text: string;
  /** of 是原文里的第几处（从 0 数）；对不上的不在里面 */
  slots: (Span & { of: number })[];
  /** 和原文一样多、秒数一样；一段都没有的是对不上 */
  segments: PromptSegment[];
}

export interface PromptMedium {
  role: (typeof ROLES)[number];
  /** 在电脑上的从哪读；还没下下来的是 null，先照 url 从原网站读 */
  src: string | null;
  /** 原网站的地址；拖进来的不是网址，是 null */
  url: string | null;
  /** 墙上用的小图，自带的整圈白边裁掉了；宽、高是裁完那一块的。视频没有 */
  small: { src: string; width: number; height: number } | null;
  width: number | null;
  height: number | null;
  seconds: number | null;
  /** 视频从头到尾的一格格画面，at 是第几秒左右的；不是视频、还没下下来的是空的 */
  frames: { at: number; src: string }[];
  /** 整张拼图，前面那一张就是从它上面切下来的一格：它只是出处，墙上不翻出来 */
  sheet: boolean;
}

export interface Prompt {
  id: number;
  kind: PromptKind;
  category: number;
  /** 用户自己放进这个分类的：不排在「最近」里 */
  filed: boolean;
  title: string;
  /** 它做什么，一句话；文字、前端两类有 */
  line: string | null;
  text: string;
  /** 原文不是中文：能看中文 */
  foreign: boolean;
  /** 还没有的是 null */
  chinese: PromptChinese | null;
  /** 作者自己给的另一种文字的那份；给的就是中文那份的不写 */
  translation: string | null;
  model: string | null;
  /** 要自己配几张参考图：0 不用，-1 要、没说几张 */
  references: number;
  /** 原文里留给人换的那几处 */
  slots: Span[];
  segments: PromptSegment[];
  media: PromptMedium[];
  /** 从哪条收藏来；收藏彻底删了的是 null */
  item: number | null;
  source: string;
  author: string;
  handle: string | null;
  url: string;
  published: Date | null;
  saved: Date;
  starred: boolean;
  /** 字不是作者打的，是从图里认、从视频里听来的：可能有错字 */
  heard: 'picture' | 'video' | null;
  /** 它在哪个合集里（一条收藏同一类有十条以上的收成一格）：合集的名字；不在的是 null */
  collection: string | null;
  /** 一套里最后做成的那条：做它以前要先做的是哪几条，照先后；自己就能用的是空的 */
  steps: number[];
  /** 什么时候移到废纸篓的；不在里面的是 null */
  trashed: Date | null;
}

/** 一条还没整理完的收藏 */
export interface ComingPrompts {
  item: number;
  phase: Exclude<Gathering['phase'], 'done'>;
  problem: string | null;
}

export interface PromptList {
  categories: PromptCategory[];
  prompts: Prompt[];
  /** 还没整理完的，后点的在前 */
  coming: ComingPrompts[];
  /** 整队停住了：为什么 */
  stopped: string | null;
  /** 没给「整理提示词」选模型 */
  unset: boolean;
  /** 没给「自动归类」选模型：新收藏里的提示词不会自己认出来，要一条条点「整理提示词」 */
  manual: boolean;
  /** 用户关掉了「保存后自动识别提示词」（待定第 302 张） */
  off: boolean;
}

export interface PromptsApi {
  /** 整份；写了 ids 只要这几条（没有了的不在里面，空的一条都不要），分类和在来的每回都给 */
  list(ids?: readonly number[]): Promise<Result<PromptList>>;
  /** 回真的变了的；这一条没有了 reason 是 gone */
  star(id: number, starred: boolean): Promise<Result<Undoable<number[]>>>;
  /** 用户改过的题目、分类，重新整理时不盖 */
  retitle(id: number, title: string): Promise<Result<Undoable<number[]>>>;
  /** 换分类：分类是哪一类的，它就去哪一类 */
  move(id: number, category: number): Promise<Result<Undoable<number[]>>>;
  /** 能换成哪几张图、哪几段视频。原来那条收藏彻底删了的 reason 是 failed，message 说为什么 */
  pictures(id: number): Promise<Result<PromptPictures>>;
  /** 换上其中一张：文件拷好了才回，回真的变了的。用户换过的，重新整理、重新配图都不动 */
  swap(id: number, to: Pick<PictureChoice, 'url' | 'tile'>): Promise<Result<Undoable<number[]>>>;
  /** 移到废纸篓；false 是放回 */
  trash(ids: readonly number[], trashed: boolean): Promise<Result<Undoable<number[]>>>;
  /** 彻底删除废纸篓里的这几条，all 是清空；回真删掉的 */
  purge(which: readonly number[] | 'all'): Promise<Result<number[]>>;
  /** 新建的排在「其他」前面；重名 reason 是 failed，message 说为什么 */
  addCategory(kind: PromptKind, name: string): Promise<Result<Undoable<PromptCategory>>>;
  renameCategory(id: number, name: string): Promise<Result<PromptCategory>>;
  /** 里面的归到「其他」，回是哪几条 */
  removeCategory(id: number): Promise<Result<Undoable<number[]>>>;
  /** 没整理成的都从头再来，停住的接上；没选模型 reason 是 unset */
  retry(): Promise<Result<number[]>>;
  /** 把这条收藏里的提示词整理出来，整理过的重来一遍。没选模型 reason 是 unset，收藏没有了是 gone。
   *  back：在收藏上点的，从它里面整理出来、移到废纸篓的也拿回来 */
  gather(id: number, back?: boolean): Promise<Result<Gathering>>;
  /** 整理到哪了；没整理过 reason 是 gone */
  gathering(id: number): Promise<Result<Gathering>>;
  /** 把一条外文的翻成中文：翻好、存好了才回，回真的变了的（已经有中文的是空的）。没给「外文翻译」选模型 reason 是 unset；
   *  翻到一半断了的，翻好的几段后台留着，再点只翻剩下的 */
  translate(id: number): Promise<Result<number[]>>;
  /** 翻到几成（0～100）；没在翻的 reason 是 gone */
  translating(id: number): Promise<Result<number>>;
  /** 在访达中选中这条的 提示词.md */
  reveal(id: number): Promise<Result<{ path: string }>>;
}

export function promptsApi({ get, send, ask, read }: ExportWire): PromptsApi {
  return {
    list: (ids) => get(PROMPTS_PATH, ids ? [`ids=${ids.join(',')}`] : [], parsePrompts, '提示词'),
    star: (id, starred) => send('POST', STAR_PROMPT_PATH, { id, starred }, undoable(parseMarked), '提示词'),
    retitle: (id, title) => send('POST', EDIT_PROMPT_PATH, { id, title }, undoable(parseMarked), '提示词'),
    move: (id, category) => send('POST', EDIT_PROMPT_PATH, { id, category }, undoable(parseMarked), '提示词'),
    pictures: (id) => get(PROMPT_PICTURES_PATH, [`id=${id}`], parsePictures, '图片'),
    swap: (id, { url, tile }) => send('POST', PROMPT_PICTURES_PATH, { id, url, ...(tile && { tile }) }, undoable(parseMarked), '提示词'),
    trash: (ids, trashed) => send('POST', TRASH_PROMPTS_PATH, { ids, trashed }, undoable(parseMarked), '提示词'),
    purge: (which) => send('POST', PURGE_PROMPTS_PATH, which === 'all' ? { all: true } : { ids: which }, parsePurged, '提示词'),
    addCategory: (kind, name) => send('POST', PROMPT_CATEGORIES_PATH, { kind, name }, undoable(readCategory), '分类'),
    renameCategory: (id, name) => send('POST', RENAME_PROMPT_CATEGORY_PATH, { id, name }, readCategory, '分类'),
    removeCategory: (id) => send('POST', REMOVE_PROMPT_CATEGORY_PATH, { id }, undoable(parseMarked), '分类'),
    retry: () => send('POST', RETRY_PROMPTS_PATH, {}, parseMarked, '提示词'),
    gather: (id, back) => send('POST', GATHER_PATH, { id, ...(back && { back }) }, parseGathering, '提示词'),
    gathering: (id) => get(GATHERING_PATH, [`id=${id}`], parseGathering, '提示词'),
    translate: (id) => send('POST', TRANSLATE_PROMPT_PATH, { id }, parseMarked, '译文'),
    translating: (id) => get(TRANSLATE_PROMPT_PATH, [`id=${id}`], (body) => (isFields(body) && isCount(body.percent) ? body.percent : null), '翻译进度'),
    reveal: async (item) => read('reveal', await ask((id) => ({ type: 'reveal', id, what: 'prompt', item })), parseSaved, '文件位置'),
  };
}

const text = (value: unknown) => (typeof value === 'string' && value ? value : null);
const isText = (value: unknown): value is string => typeof value === 'string';
const size = (value: unknown) => (isCount(value) && value > 0 ? value : null);
const known = <T extends string>(names: readonly T[], value: unknown) => names.find((one) => one === value);

export function parseGathering(body: unknown): Gathering | null {
  if (!isFields(body)) return null;
  const phase = known(PHASES, body.phase);
  const { made = 0, missed = 0 } = body;
  if (!phase || !isCount(made) || !isCount(missed)) return null;
  return { phase, made, missed, none: text(body.none), problem: text(body.problem) };
}

/** 有一处读不懂就整个算读不懂 */
export function parsePrompts(body: unknown): PromptList | null {
  if (!isFields(body)) return null;
  const categories = every(body.categories, parseCategory), prompts = every(body.prompts, parsePrompt), coming = every(body.coming, parseComing);
  return categories && prompts && coming
    && { categories, prompts, coming, stopped: text(body.stopped), unset: body.unset === true, manual: body.manual === true, off: body.off === true };
}

function every<T>(list: unknown, parse: (raw: Record<string, unknown>) => T | null): T[] | null {
  if (!Array.isArray(list)) return null;
  const read = list.map((raw) => (isFields(raw) ? parse(raw) : null));
  return read.some((one) => one === null) ? null : (read as T[]);
}

function parseCategory({ id, kind, name, rest, own }: Record<string, unknown>): PromptCategory | null {
  const found = known(PROMPT_KINDS, kind);
  return isInteger(id) && found && isText(name) ? { id, kind: found, name, rest: rest === true, own: own === true } : null;
}

const readCategory = (body: unknown) => (isFields(body) ? parseCategory(body) : null);

function parseComing(raw: Record<string, unknown>): ComingPrompts | null {
  const phase = known(PHASES, raw.phase);
  return isInteger(raw.item) && phase && phase !== 'done' ? { item: raw.item, phase, problem: text(raw.problem) } : null;
}

const parseSpan = ({ at, length }: Record<string, unknown>): Span | null => (isCount(at) && isCount(length) ? { at, length } : null);

function parseSegment(raw: Record<string, unknown>): PromptSegment | null {
  const { start, end } = raw, span = parseSpan(raw);
  return span && Number.isFinite(start) && Number.isFinite(end) ? { ...span, start: start as number, end: end as number, line: text(raw.line) } : null;
}

function parseSlotOf(raw: Record<string, unknown>) {
  const span = parseSpan(raw);
  return span && isCount(raw.of) ? { ...span, of: raw.of } : null;
}

function parseChinese(raw: unknown): PromptChinese | null {
  if (!isFields(raw)) return null;
  const slots = every(raw.slots, parseSlotOf), segments = every(raw.segments, parseSegment);
  return isText(raw.text) && slots && segments ? { text: raw.text, slots, segments } : null;
}

function parseMedium(raw: Record<string, unknown>): PromptMedium | null {
  const role = known(ROLES, raw.role), small = isFields(raw.small) ? raw.small : null, frames = every(raw.frames ?? [], parseFrame);
  if (!role || !isText(raw.url) || !frames) return null;
  const width = size(small?.width), height = size(small?.height), src = text(small?.src);
  return {
    role, src: text(raw.src), url: /^https?:\/\//.test(raw.url) ? raw.url : null, small: src && width && height ? { src, width, height } : null,
    width: size(raw.width), height: size(raw.height), seconds: Number.isFinite(raw.seconds) ? (raw.seconds as number) : null, frames, sheet: raw.sheet === true,
  };
}

const parseFrame = ({ at, src }: Record<string, unknown>) => (Number.isFinite(at) && isText(src) ? { at: at as number, src } : null);

function parsePrompt(raw: Record<string, unknown>): Prompt | null {
  const { id, category, title, text: words, references, source, author, url } = raw;
  const kind = known(PROMPT_KINDS, raw.kind), saved = parseTime(raw.saved);
  const slots = every(raw.slots, parseSpan), segments = every(raw.segments, parseSegment), media = every(raw.media, parseMedium);
  const chinese = raw.chinese === undefined ? undefined : parseChinese(raw.chinese);
  if (!isInteger(id) || !kind || !isInteger(category) || !isText(title) || !isText(words) || !isInteger(references)) return null;
  if (!slots || !segments || !media || chinese === null || !isText(source) || !isText(author) || !isText(url) || !saved) return null;
  return {
    id, kind, category, filed: raw.filed === true, title, line: text(raw.line), text: words, foreign: raw.foreign === true, chinese: chinese ?? null,
    translation: text(raw.translation), model: text(raw.model), references, slots, segments, media,
    item: isInteger(raw.item) ? raw.item : null, source, author, handle: text(raw.handle), url, published: parseTime(raw.published), saved,
    starred: raw.starred === true, heard: known(['picture', 'video'] as const, raw.heard) ?? null, collection: text(raw.collection),
    steps: Array.isArray(raw.steps) ? raw.steps.filter(isInteger) : [], trashed: parseTime(raw.trashed),
  };
}
