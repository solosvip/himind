// 知识库在外框对象上的几样入口合在一处：读和改（api.ts）、拆（extractApi.ts）。
import { knowledgeApi, type KnowledgeApi } from './api';
import { extractApi, type ExtractApi } from './extractApi';

export interface KnowledgeShell {
  knowledge: KnowledgeApi;
  /** 存到知识库：拆、进度、试跑 */
  extract: ExtractApi;
}

export const knowledgeShell = (io: Parameters<typeof knowledgeApi>[0]): KnowledgeShell => ({ knowledge: knowledgeApi(io), extract: extractApi(io) });
