// 知识库在外框对象上的几样入口合在一处：读和改（api.ts）、拆（extractApi.ts）、自动读取（study.ts）。
import { knowledgeApi, type KnowledgeApi } from './api';
import { extractApi, type ExtractApi } from './extractApi';
import { studyApi, type StudyApi } from './study';

export interface KnowledgeShell {
  knowledge: KnowledgeApi;
  /** 照拆解方向拆：重新拆解、进度、试跑 */
  extract: ExtractApi;
  /** 自动读取：开关、读到哪了、花了多少、补读以前的 */
  study: StudyApi;
}

export const knowledgeShell = (io: Parameters<typeof knowledgeApi>[0]): KnowledgeShell =>
  ({ knowledge: knowledgeApi(io), extract: extractApi(io), study: studyApi(io) });
