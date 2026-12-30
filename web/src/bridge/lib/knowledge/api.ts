// 知识库的请求（后台那边的路径在 app/Sources/Shared/KnowledgeAPI.swift）。读不懂整个算没读到，不画一半对一半错的树。
import type { Result } from '../shell';
import { changed, type Changed, type KnowledgeChange } from './change';
import { directions, entries, entry, type Directions, type Entry, type EntryList, type IdeaState } from './entry';
import { found, type FindAsk, type KnowledgeFound } from './find';
import { original, type Original } from './original';
import { recent, waiting, type Recent, type Waiting } from './records';
import { topic, type Topic } from './topic';
import { branch, topics, tree, type KnowledgeBranch, type KnowledgeTree, type TopicPage } from './tree';

export const KNOWLEDGE_TREE_PATH = '/v1/knowledge/tree';
export const KNOWLEDGE_BRANCH_PATH = '/v1/knowledge/branch';
export const KNOWLEDGE_TOPICS_PATH = '/v1/knowledge/topics';
export const KNOWLEDGE_TOPIC_PATH = '/v1/knowledge/topic';
export const KNOWLEDGE_ORIGINAL_PATH = '/v1/knowledge/original';
export const KNOWLEDGE_CHANGE_PATH = '/v1/knowledge/change';
export const KNOWLEDGE_DIRECTIONS_PATH = '/v1/knowledge/directions';
export const KNOWLEDGE_ENTRIES_PATH = '/v1/knowledge/entries';
export const KNOWLEDGE_ENTRY_PATH = '/v1/knowledge/entry';
export const KNOWLEDGE_WAITING_PATH = '/v1/knowledge/waiting';
export const KNOWLEDGE_RECENT_PATH = '/v1/knowledge/recent';
export const KNOWLEDGE_FIND_PATH = '/v1/knowledge/find';
/** 后台一回最多给几个主题 */
export const KNOWLEDGE_MOST = 200;

export interface KnowledgeApi {
  /** 整棵树：主干、分支、主题，土里的几组点 */
  tree(): Promise<Result<KnowledgeTree>>;
  /** 一个主干、分支、下级分支的页：下一层一处一组 */
  branch(id: string): Promise<Result<KnowledgeBranch>>;
  /** 一处底下全部主题里的一截；heads：归在别的主题下面的不单列 */
  topics(id: string, offset: number, heads?: boolean): Promise<Result<TopicPage>>;
  /** 一个主题的一页 */
  topic(id: string): Promise<Result<Topic>>;
  /** 一条收藏的原文，查过的几句标在字上；key 是「来源/平台编号」 */
  original(key: string): Promise<Result<Original>>;
  /** 拆解方向，每个带着拆出了几个条目 */
  directions(): Promise<Result<Directions>>;
  /** 一个方向下的一截条目，新拆的在前；group 只要这一组，state 只要这一种选题 */
  entries(direction: string, offset: number, group?: string, state?: IdeaState): Promise<Result<EntryList>>;
  /** 一个条目的页 */
  entry(id: string): Promise<Result<Entry>>;
  /** 待归类的一截 */
  waiting(offset: number): Promise<Result<Waiting>>;
  /** 最近更新的一截，新的在前 */
  recent(offset: number): Promise<Result<Recent>>;
  /** 在知识库里找一句话 */
  find(q: string, ask?: FindAsk): Promise<Result<KnowledgeFound>>;
  /** 改一样东西 */
  change(change: KnowledgeChange): Promise<Result<Changed>>;
}

export function knowledgeApi(shell: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): KnowledgeApi {
  const at = (id: string) => `id=${encodeURIComponent(id)}`;
  return {
    tree: () => shell.get(KNOWLEDGE_TREE_PATH, [], (body) => tree(body) ?? null, '知识树'),
    // 直接挂着的那一组要全列：多要一些
    branch: (id) => shell.get(KNOWLEDGE_BRANCH_PATH, [at(id), `rows=${KNOWLEDGE_MOST}`], (body) => branch(body) ?? null, '这一页'),
    topics: (id, offset, heads) =>
      shell.get(
        KNOWLEDGE_TOPICS_PATH,
        [at(id), heads ? 'heads=1' : null, `offset=${offset}`, `limit=${KNOWLEDGE_MOST}`],
        (body) => topics(body) ?? null,
        '这一页',
      ),
    topic: (id) => shell.get(KNOWLEDGE_TOPIC_PATH, [at(id)], (body) => topic(body) ?? null, '这个主题'),
    original: (key) => shell.get(KNOWLEDGE_ORIGINAL_PATH, [`key=${encodeURIComponent(key)}`], (body) => original(body) ?? null, '这条收藏的原文'),
    directions: () => shell.get(KNOWLEDGE_DIRECTIONS_PATH, [], (body) => directions(body) ?? null, '知识库'),
    entries: (direction, offset, group, state) =>
      shell.get(
        KNOWLEDGE_ENTRIES_PATH,
        [
          `direction=${encodeURIComponent(direction)}`,
          group === undefined ? null : `group=${encodeURIComponent(group)}`,
          state ? `state=${state}` : null,
          `offset=${offset}`,
          `limit=${KNOWLEDGE_MOST}`,
        ],
        (body) => entries(body) ?? null,
        '这一页',
      ),
    entry: (id) => shell.get(KNOWLEDGE_ENTRY_PATH, [at(id)], (body) => entry(body) ?? null, '这个条目'),
    waiting: (offset) => shell.get(KNOWLEDGE_WAITING_PATH, [`offset=${offset}`, `limit=${KNOWLEDGE_MOST}`], (body) => waiting(body) ?? null, '待归类'),
    recent: (offset) => shell.get(KNOWLEDGE_RECENT_PATH, [`offset=${offset}`, `limit=${KNOWLEDGE_MOST}`], (body) => recent(body) ?? null, '最近更新'),
    find: (q, { wait, words } = {}) =>
      shell.get(
        KNOWLEDGE_FIND_PATH,
        [`q=${encodeURIComponent(q)}`, wait ? 'wait=1' : null, words ? 'words=1' : null],
        (body) => found(body) ?? null,
        '搜索结果',
      ),
    change: (change) => shell.send('POST', KNOWLEDGE_CHANGE_PATH, change, (body) => changed(body) ?? null, '这次修改'),
  };
}
