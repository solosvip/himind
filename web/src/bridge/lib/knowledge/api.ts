// 知识库的请求（后台那边的路径在 app/Sources/Shared/KnowledgeAPI.swift）。读不懂整个算没读到，不画一半对一半错的树。
import type { Result } from '../shell';
import { tree, type KnowledgeTree } from './tree';

export const KNOWLEDGE_TREE_PATH = '/v1/knowledge/tree';

export interface KnowledgeApi {
  /** 整棵树：主干、分支、主题，土里的几组点 */
  tree(): Promise<Result<KnowledgeTree>>;
}

export function knowledgeApi(shell: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): KnowledgeApi {
  return { tree: () => shell.get(KNOWLEDGE_TREE_PATH, [], (body) => tree(body) ?? null, '知识树') };
}
