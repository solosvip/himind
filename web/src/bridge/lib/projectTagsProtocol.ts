// GitHub 项目的用途标签表和待确认的建议（GitHub这条线第 15 张），照后台的 app/Sources/Shared/ProjectTagsAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// AI 写介绍时只从表里挑；想用表里没有的标签、想开新分类先列在 proposals，用户同意了才加。技术标签不归表管，这里只列眼下用着的。
import type { ImportWire } from './importProtocol';
import { isCount, isFields, isInteger } from './protocol';
import type { Result } from './shell';
import { undoable, type Undoable } from './trashProtocol';

export const PROJECT_TAGS_PATH = '/v1/github/tags';
export const PROJECT_TAGS_CHANGE_PATH = '/v1/github/tags/change';
export const PROJECT_TAGS_PATHS = [PROJECT_TAGS_PATH, PROJECT_TAGS_CHANGE_PATH];

/** 一个标签最多几个字、写给 AI 的说明最多几个字 */
export const MAX_TAG_NAME = 20;
export const MAX_TAG_NOTE = 200;

export interface ProjectTag {
  name: string;
  /** 几个项目用着 */
  count: number;
  /** 写给 AI 的说明：什么样的项目贴它 */
  note: string | null;
}

/** AI 提的：想加的标签、想开的分类 */
export interface TagProposal {
  id: number;
  kind: 'tag' | 'category';
  name: string;
  /** 是哪几个项目提的 */
  projects: { id: number; name: string }[];
}

export interface ProjectTags {
  /** 标签表里的都在，没用上的也列；用得多的在前 */
  usage: ProjectTag[];
  tech: ProjectTag[];
  /** 先提的在前 */
  proposals: TagProposal[];
}

/** 改一样。edit 没写的不动；merge 合成 to（其中一个，或者新名字）；fold 是改用已有的：标签写 to，分类写 category */
export type TagChange =
  | { action: 'add'; name: string; note?: string }
  | { action: 'edit'; name: string; to?: string; note?: string }
  | { action: 'merge'; names: readonly string[]; to: string }
  | { action: 'delete'; name: string }
  | { action: 'accept' | 'ignore'; proposal: number }
  | { action: 'fold'; proposal: number; to: string }
  | { action: 'fold'; proposal: number; category: number };

export interface TagsChanged {
  tags: ProjectTags;
  /** 几个项目跟着变了 */
  projects: number;
  /** 提过它、但标签已经满了没加上的有几个 */
  full: number;
}

export interface ProjectTagsApi {
  list(): Promise<Result<ProjectTags>>;
  change(change: TagChange): Promise<Result<Undoable<TagsChanged>>>;
}

export function projectTagsApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): ProjectTagsApi {
  return {
    list: () => get(PROJECT_TAGS_PATH, [], parseProjectTags, 'GitHub 标签'),
    change: (change) => send('POST', PROJECT_TAGS_CHANGE_PATH, change, undoable(parseTagsChanged), 'GitHub 标签'),
  };
}

/** 读不懂的那一个丢掉 */
export function parseProjectTags(body: unknown): ProjectTags | null {
  if (!isFields(body) || !Array.isArray(body.usage) || !Array.isArray(body.tech) || !Array.isArray(body.proposals)) return null;
  return { usage: body.usage.flatMap(tag), tech: body.tech.flatMap(tag), proposals: body.proposals.flatMap(proposal) };
}

export function parseTagsChanged(body: unknown): TagsChanged | null {
  if (!isFields(body) || !isCount(body.projects)) return null;
  const tags = parseProjectTags(body.tags);
  return tags && { tags, projects: body.projects, full: isCount(body.full) ? body.full : 0 };
}

const said = (value: unknown) => (typeof value === 'string' && value ? value : null);

function tag(raw: unknown): ProjectTag[] {
  if (!isFields(raw) || !said(raw.name) || !isCount(raw.count)) return [];
  return [{ name: raw.name as string, count: raw.count, note: said(raw.note) }];
}

function proposal(raw: unknown): TagProposal[] {
  if (!isFields(raw) || !isInteger(raw.id) || !said(raw.name) || (raw.kind !== 'tag' && raw.kind !== 'category') || !Array.isArray(raw.projects)) return [];
  const projects = raw.projects.flatMap((one) => (isFields(one) && isInteger(one.id) && said(one.name) ? [{ id: one.id, name: one.name as string }] : []));
  return [{ id: raw.id, kind: raw.kind, name: raw.name as string, projects }];
}
