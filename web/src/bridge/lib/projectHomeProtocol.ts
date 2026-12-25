// GitHub 首页要的几样（GitHub这条线第 11 张），照后台的 app/Sources/Shared/ProjectHomeAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 项目的名字、作者、封面、分类跟着列表那一条来，这里只有列表里没有的：原简介、话题、中文介绍、介绍写到哪了、是不是刚收进来的。
import { parseIntroState, type IntroState } from './articleProtocol';
import type { ImportWire } from './importProtocol';
import { parseProjectIntro, type ProjectIntro } from './projectIntro';
import { isCount, isFields, isInteger } from './protocol';
import type { Result } from './shell';

export const PROJECT_HOME_PATH = '/v1/github/projects';
export const PROJECT_SHELVE_PATH = '/v1/github/projects/shelve';
export const PROJECT_TAGS_PATH = '/v1/github/tags';
export const PROJECT_HOME_PATHS = [PROJECT_HOME_PATH, PROJECT_SHELVE_PATH, PROJECT_TAGS_PATH];

/** 自己改标签时能挑的（第 13 张），用得多的在前 */
export interface ProjectTags {
  usage: { name: string; count: number }[];
  tech: { name: string; count: number }[];
}

export interface HomeFacts {
  id: number;
  /** GitHub 上的原简介 */
  description: string | null;
  topics: string[];
  license: string | null;
  intro: ProjectIntro | null;
  /** 介绍写到哪了；写好了的是 null */
  state: IntroState | null;
  /** 刚收进来、还没看过的 */
  fresh: boolean;
}

export interface ProjectHomeApi {
  /** 全部项目的；给了编号只要这几个（没有了的不回） */
  read(ids?: readonly number[]): Promise<Result<HomeFacts[]>>;
  /** 刚收进来的都看过了，不再单独摆在最上面 */
  shelve(): Promise<Result<true>>;
  tags(): Promise<Result<ProjectTags>>;
}

export function projectHomeApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): ProjectHomeApi {
  return {
    read: (ids) => get(PROJECT_HOME_PATH, ids ? [`ids=${ids.join(',')}`] : [], parseHomeFacts, 'GitHub 项目'),
    shelve: () => send('POST', PROJECT_SHELVE_PATH, {}, (body) => (isFields(body) && body.ok === true ? true : null), 'GitHub 项目'),
    tags: () => get(PROJECT_TAGS_PATH, [], parseProjectTags, 'GitHub 标签'),
  };
}

export function parseProjectTags(body: unknown): ProjectTags | null {
  if (!isFields(body) || !Array.isArray(body.usage) || !Array.isArray(body.tech)) return null;
  const read = (list: unknown[]) =>
    list.flatMap((one) => (isFields(one) && typeof one.name === 'string' && isCount(one.count) ? [{ name: one.name, count: one.count }] : []));
  return { usage: read(body.usage), tech: read(body.tech) };
}

export function parseHomeFacts(body: unknown): HomeFacts[] | null {
  if (!isFields(body) || !Array.isArray(body.projects)) return null;
  const list = body.projects.map(parseOne);
  return list.includes(null) ? null : (list as HomeFacts[]);
}

function parseOne(raw: unknown): HomeFacts | null {
  if (!isFields(raw) || !isInteger(raw.id) || typeof raw.fresh !== 'boolean' || !Array.isArray(raw.topics)) return null;
  const said = (value: unknown) => (typeof value === 'string' && value ? value : null);
  return {
    id: raw.id,
    description: said(raw.description),
    topics: raw.topics.filter((one): one is string => typeof one === 'string' && one !== ''),
    license: said(raw.license),
    intro: parseProjectIntro(raw.intro),
    state: parseIntroState(raw.state),
    fresh: raw.fresh,
  };
}
