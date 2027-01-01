// 知识库里改东西只有一个门（后台那边是 KnowledgeChangeMessages.swift）：每改一次算一回，能撤回。
// 这里只列窗口里用得到的几种；每种的样子见 app/Tests/Samples/knowledge/changes.json。
import type { EntryUse, IdeaState } from './entry';
import { list, maybe, record, text, type Read } from './reader';

/** 只有拆解方向有的两种（设置「拆解方向」那一页）：几个开关，新建一个方向（名称、给 AI 的说明、适用内容） */
export type DirectionChange =
  | { op: 'edit'; id: string; field: 'on' | 'preset' | 'settles'; on: boolean }
  | { op: 'create'; kind: 'direction'; name: string; text: string; when: string; use: EntryUse };

export type KnowledgeChange =
  /** 改一栏字：主题的名称、简介，一段正文，一句说法和标记，条目的题目、摘要、短栏，拆解方向的栏（词表是 id = 'words'、field = 单子名） */
  | { op: 'edit'; id: string; field: string; text: string }
  /** 改一页（to）上的一行：那一页照这几个字写，整句和别的页跟着改意思 */
  | { op: 'edit'; id: string; to: string; field: 'short'; text: string }
  /** 以前写成一段段正文的主题，换成一行一件事的排法 */
  | { op: 'layout'; id: string }
  /** 恢复为 AI 写的内容 */
  | { op: 'reset'; id: string; field: string }
  | { op: 'star'; id: string; on: boolean }
  /** 选题写没写过；写了的可以带发出去的网址，不带就是没有 */
  | { op: 'status'; id: string; state: IdeaState; url?: string }
  /** 主题移到别的分支、归到别的主题下面；说法、一个方面移到别的主题。说法能放在好几页上，page 写从哪一页（主题）移走，别的页上的还在 */
  | { op: 'move'; ids: readonly string[]; to: string; page?: string }
  | { op: 'merge'; ids: readonly string[]; into: string }
  /** 这两页不是同一样东西：以后不再提 */
  | { op: 'apart'; ids: readonly string[] }
  /** 在一个主题里添一段自己写的 */
  | { op: 'create'; kind: 'paragraph'; to: string; text: string }
  /** 段落照新的顺序排 */
  | { op: 'order'; ids: readonly string[] }
  /** 待归类里的一项（或一句）放到树上：to 是主题、分支或主干；写了 name 就用它给新主题起名 */
  | { op: 'place'; id: string; to: string; name?: string }
  /** 同意新增一根主干 */
  | { op: 'accept'; id: string; name: string }
  /** 新增一根主干：等着放在它下面的几页自己上去 */
  | { op: 'create'; kind: 'trunk'; name: string }
  /** 删一段、移出一个条目；待归类里的一项、一句、一根提议的主干 */
  | { op: 'remove'; id: string }
  /** 从主题 to 的「相关资源」里移除一个条目：它还在知识库里 */
  | { op: 'hide'; id: string; to: string }
  | { op: 'undo'; turn: string }
  /** 删掉一回整理时的选择：页上写好的不动 */
  | { op: 'forget'; turn: string }
  | DirectionChange;

/** turn 是这一回的编号；topics 是动到的主题；id 是新添出来的那一样；kept 是撤回时因为后来又改过而没退的 */
export const changed = record({ turn: text, topics: list(text), id: maybe(text), kept: maybe(list(text)) });
export type Changed = Read<typeof changed>;
