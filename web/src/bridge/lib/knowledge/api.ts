// 知识库的请求（后台那边的路径在 app/Sources/Shared/KnowledgeAPI.swift）。读不懂整个算没读到，不画一半对一半错的树。
import type { Result } from '../shell';
import { branch, topics, tree, type KnowledgeBranch, type KnowledgeTree, type TopicPage } from './tree';

export const KNOWLEDGE_TREE_PATH = '/v1/knowledge/tree';
export const KNOWLEDGE_BRANCH_PATH = '/v1/knowledge/branch';
export const KNOWLEDGE_TOPICS_PATH = '/v1/knowledge/topics';
/** 后台一回最多给几个主题 */
export const KNOWLEDGE_MOST = 200;

export interface KnowledgeApi {
  /** 整棵树：主干、分支、主题，土里的几组点 */
  tree(): Promise<Result<KnowledgeTree>>;
  /** 一个主干、分支、下级分支的页：下一层一处一组 */
  branch(id: string): Promise<Result<KnowledgeBranch>>;
  /** 一处底下全部主题里的一截 */
  topics(id: string, offset: number): Promise<Result<TopicPage>>;
}

export function knowledgeApi(shell: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): KnowledgeApi {
  const at = (id: string) => `id=${encodeURIComponent(id)}`;
  return {
    tree: () => shell.get(KNOWLEDGE_TREE_PATH, [], (body) => tree(body) ?? null, '知识树'),
    // 一组要列最近更新的几个，后台不照新旧排：多要一些，页面自己排
    branch: (id) => shell.get(KNOWLEDGE_BRANCH_PATH, [at(id), `rows=${KNOWLEDGE_MOST}`], (body) => branch(body) ?? null, '这一页'),
    topics: (id, offset) =>
      shell.get(KNOWLEDGE_TOPICS_PATH, [at(id), `offset=${offset}`, `limit=${KNOWLEDGE_MOST}`], (body) => topics(body) ?? null, '这一页'),
  };
}
