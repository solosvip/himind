// 一个 GitHub 项目的中文介绍（GitHub这条线第 06 张起）：HiGitHub 搬来的、AI 写的都是这一份，跟着「存下了什么」（articleProtocol）一起到。
// 后台的 app/Sources/Shared/ProjectIntro.swift，样例在 app/Tests/Samples/WindowMessages.json。
import { isFields } from './protocol';

/** 用户能自己改的几样（第 13 张） */
export const INTRO_PARTS = ['line', 'about', 'abilities', 'scenes', 'tags', 'tech'] as const;
export type IntroPart = (typeof INTRO_PARTS)[number];

export interface ProjectIntro {
  /** 一句话：墙上那一句也是它 */
  line: string;
  /** 是什么：一小段 */
  about: string;
  /** 能做什么 */
  abilities: string[];
  /** 什么时候用得上 */
  scenes: string[];
  /** 怎么用上：什么形式的东西、要不要自己搭起来、要不要先填密钥；早先写的没有这一样，是 null */
  usage: { forms: string[]; selfHost: boolean; needsKey: boolean } | null;
  /** 别人会怎么叫它；早先写的没有，是空的 */
  aliases: string[];
  /** 用途标签 */
  tags: string[];
  /** 技术标签 */
  tech: string[];
  /** 用户自己改过的几样：AI 重写时留着 */
  edited: IntroPart[];
}

const said = (value: unknown) => (typeof value === 'string' ? value : '');
const list = (value: unknown) => (Array.isArray(value) ? value.filter((one): one is string => typeof one === 'string' && one !== '') : []);

/** 没有、读不懂是 null：照没有介绍的画 */
export function parseProjectIntro(raw: unknown): ProjectIntro | null {
  if (!isFields(raw) || typeof raw.line !== 'string') return null;
  const usage = isFields(raw.usage) && typeof raw.usage.self_host === 'boolean' && typeof raw.usage.needs_key === 'boolean' ? raw.usage : null;
  return {
    line: raw.line,
    about: said(raw.about),
    abilities: list(raw.abilities),
    scenes: list(raw.scenes),
    usage: usage && { forms: list(usage.forms), selfHost: usage.self_host === true, needsKey: usage.needs_key === true },
    aliases: list(raw.aliases),
    tags: list(raw.tags),
    tech: list(raw.tech),
    edited: INTRO_PARTS.filter((part) => list(raw.edited).includes(part)),
  };
}
