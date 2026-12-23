// 知识库（第 1 段第 34 张工单，新原型 知识库.js、入库.js、数据-知识库.js）：知识库和收藏是两套东西，条目是 AI 照你的知识库规则「编译」出来的长文。
// 一进知识库要全部分类、条目类型和每条的摘要（GET /v1/kb，知识库是几百条的量，不分段）；打开一条再要正文（/v1/kb/entry）。
// 条目的正文是 Obsidian 写法的 MD（和真知识库里的文件一样，去掉开头的属性区和 # 标题；认知时间线也在里面，是一张表），网页用 markdown 模块排；
// 相关条目另给编号（入库时两边互相写上，后台从「## 相关」里的双链认出来），网页画成能点的行。
// 进知识库三步：判断（/v1/kb/judge，AI 定类型、分类、标签、查重、相关条目）→ 你改了确认 → 编译（/v1/kb/compile，回预览用的草稿）→ 确认入库（/v1/kb/add，带撤销编号）。
// 这一段后台还没有知识库，只有检查里的假外框回（docs/adr/0007：没接数据的页面先藏起来）；第 4 段接数据时后台照这份给。
// 字段名在线上用下划线；读不懂整个算读不懂，不半截显示。
import { isCount, isFields, isInteger } from './protocol';

export const KB_PATH = '/v1/kb';
export const KB_ENTRY_PATH = '/v1/kb/entry';
export const KB_DIR_PATH = '/v1/kb/dirs';
export const KB_ORDER_PATH = '/v1/kb/dirs/order';
export const KB_JUDGE_PATH = '/v1/kb/judge';
export const KB_COMPILE_PATH = '/v1/kb/compile';
export const KB_ADD_PATH = '/v1/kb/add';

/** 列表里的一条：类型、分类、什么时候收的（「2026-10-17」，按天）、标签、从哪条收藏来的、一两句摘要 */
export interface KbEntry {
  id: number;
  type: string;
  dir: string;
  title: string;
  addedOn: string;
  updatedOn: string;
  tags: string[];
  /** 从哪条收藏编译来的（「推文 · 独立开发者小蓝」）；自己写的、收藏删掉了是 null */
  source: { item: number | null; label: string } | null;
  abstract: string;
}

/** 打开的一条：正文（MD）、相关的几条（编号）、条目文件在哪（复制给 AI 读） */
export interface KbFull extends KbEntry {
  body: string;
  related: number[];
  path: string;
}

/** 知识库的全部：分类（照侧栏的顺序）、条目类型、条目（新收的在前） */
export interface Kb {
  dirs: string[];
  types: string[];
  entries: KbEntry[];
}

/** 遇到相近条目时怎么办 */
export const DUP_CHOICES = ['更新已有条目', '合并', '新建条目'] as const;
export type DupChoice = (typeof DUP_CHOICES)[number];

/** AI 判断的结果，你在第 1 步里改：why 是写在每一项下面的那句「为什么这样定」 */
export interface KbPlan {
  /** 原文的标题（推文这种没有标题的，AI 起一个） */
  title: string;
  type: string;
  dir: string;
  tags: string[];
  why: { type: string; dir: string };
  /** 相近的那一条；没有是 null */
  dup: { id: number; title: string } | null;
  dupChoice: DupChoice;
  /** 候选的相关条目：rel 是什么关系（「共享概念」），keep 是勾没勾 */
  related: { id: number; title: string; rel: string; keep: boolean }[];
}

const isString = (v: unknown): v is string => typeof v === 'string';
const isStrings = (v: unknown): v is string[] => Array.isArray(v) && v.every(isString);
const isDay = (v: unknown): v is string => isString(v) && /^\d{4}-\d{2}-\d{2}$/.test(v);

function parseSource(raw: unknown): KbEntry['source'] | undefined {
  if (raw === undefined || raw === null) return null;
  if (!isFields(raw) || !isString(raw.label)) return undefined;
  const item = raw.item === undefined || raw.item === null ? null : isInteger(raw.item) && raw.item > 0 ? raw.item : undefined;
  return item === undefined ? undefined : { item, label: raw.label };
}

export function parseEntry(raw: unknown): KbEntry | null {
  if (!isFields(raw) || !isInteger(raw.id) || raw.id <= 0) return null;
  const { type, dir, title, abstract, tags } = raw;
  if (!isString(type) || !isString(dir) || !isString(title) || !isString(abstract) || !isStrings(tags)) return null;
  if (!isDay(raw.added_on) || !isDay(raw.updated_on)) return null;
  const source = parseSource(raw.source);
  if (source === undefined) return null;
  return { id: raw.id, type, dir, title, addedOn: raw.added_on, updatedOn: raw.updated_on, tags, source, abstract };
}

export function parseKb(body: unknown): Kb | null {
  if (!isFields(body) || !isStrings(body.dirs) || !isStrings(body.types) || !Array.isArray(body.entries)) return null;
  const entries = body.entries.map(parseEntry);
  return entries.every((one) => one !== null) ? { dirs: body.dirs, types: body.types, entries: entries as KbEntry[] } : null;
}

export function parseFull(body: unknown): KbFull | null {
  const entry = parseEntry(body);
  if (!entry || !isFields(body) || !isString(body.body) || !Array.isArray(body.related) || !isString(body.path)) return null;
  if (!body.related.every((one) => isInteger(one) && one > 0)) return null;
  return { ...entry, body: body.body, related: body.related as number[], path: body.path };
}

/** 编译出来的草稿：还没入库，编号是 0 */
export function parseDraft(body: unknown): KbFull | null {
  if (!isFields(body) || body.id !== 0) return null;
  const full = parseFull({ ...body, id: 1 });
  return full && { ...full, id: 0 };
}

export function parsePlan(body: unknown): KbPlan | null {
  if (!isFields(body)) return null;
  const { title, type, dir, tags, why, dup, dup_choice: dupChoice, related } = body;
  if (!isString(title) || !isString(type) || !isString(dir) || !isStrings(tags) || !isFields(why) || !isString(why.type) || !isString(why.dir)) return null;
  const near = dup === undefined || dup === null ? null : isFields(dup) && isInteger(dup.id) && isString(dup.title) ? { id: dup.id, title: dup.title } : undefined;
  const choice = DUP_CHOICES.find((one) => one === dupChoice);
  if (near === undefined || !choice || !Array.isArray(related)) return null;
  const rows = related.map((one) => (isFields(one) && isInteger(one.id) && isString(one.title) && isString(one.rel) && typeof one.keep === 'boolean' ? { id: one.id, title: one.title, rel: one.rel, keep: one.keep } : null));
  if (rows.some((one) => one === null)) return null;
  return { title, type, dir, tags, why: { type: why.type, dir: why.dir }, dup: near, dupChoice: choice, related: rows as KbPlan['related'] };
}

/** 发给后台的判断结果（你改过的） */
export const planBody = (item: number, plan: KbPlan) => ({
  item,
  title: plan.title,
  type: plan.type,
  dir: plan.dir,
  tags: plan.tags,
  dup: plan.dup?.id ?? null,
  dup_choice: plan.dupChoice,
  related: plan.related.filter((one) => one.keep).map((one) => one.id),
});

/** 入库以后：新条目的编号、撤销编号 */
export function parseAdded(body: unknown): { entry: number; undo: number } | null {
  return isFields(body) && isInteger(body.entry) && body.entry > 0 && isCount(body.undo) && body.undo > 0 ? { entry: body.entry, undo: body.undo } : null;
}
