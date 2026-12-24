// 知识库里改东西只有一个门（后台那边是 KnowledgeChangeMessages.swift）：每改一次算一回，能撤回。
// 这里只列窗口里用得到的几种；每种的样子见 app/Tests/Samples/knowledge/changes.json。
import { list, maybe, record, text, type Read } from './reader';

export type KnowledgeChange =
  /** 改一栏字：名称、简介、一段正文、一句说法、说法的标记 */
  | { op: 'edit'; id: string; field: 'name' | 'line' | 'text' | 'mark'; text: string }
  /** 恢复为 AI 写的内容 */
  | { op: 'reset'; id: string; field: string }
  | { op: 'star'; id: string; on: boolean }
  /** 主题移到别的分支；说法、一个方面移到别的主题 */
  | { op: 'move'; ids: readonly string[]; to: string }
  | { op: 'merge'; ids: readonly string[]; into: string }
  /** 在一个主题里添一段自己写的 */
  | { op: 'create'; kind: 'paragraph'; to: string; text: string }
  /** 段落照新的顺序排 */
  | { op: 'order'; ids: readonly string[] }
  | { op: 'remove'; id: string }
  | { op: 'undo'; turn: string };

/** turn 是这一回的编号；topics 是动到的主题；id 是新添出来的那一样；kept 是撤回时因为后来又改过而没退的 */
export const changed = record({ turn: text, topics: list(text), id: maybe(text), kept: maybe(list(text)) });
export type Changed = Read<typeof changed>;
