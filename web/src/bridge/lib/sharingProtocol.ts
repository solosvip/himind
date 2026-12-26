// 设置「给其他 AI 用」里「本地模型」那几条路和回话的格式（本地模型共享第 03 张，docs/adr/0018），照后台的 app/Sources/Shared/ModelSharingAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json 的 sharing、sharingAdded、programKey。程序的密钥只在添的那一回、点「复制密钥」时回给网页，网页不存。
import { isCount, isFields } from './protocol';

export const SHARING_PATH = '/v1/local/sharing';
export const SHARING_CHANGE_PATH = '/v1/local/sharing/change';
export const SHARING_KEY_PATH = '/v1/local/sharing/key';
/** 外框照它转给后台（WindowAPI.forwarded 里也是这几条） */
export const SHARING_PATHS: readonly string[] = [SHARING_PATH, SHARING_CHANGE_PATH, SHARING_KEY_PATH];

/** 一个程序今天用了几回、算了几段字、转了几秒声音 */
export interface SharingUsage {
  requests: number;
  texts: number;
  seconds: number;
}

/** 一个拿了密钥的程序 */
export interface SharingProgram {
  id: string;
  /** 用户起的名字（「记忆系统」） */
  name: string;
  /** 什么时候添的、最近一回什么时候用的（「2026-12-04 21:05」，照这台电脑的时区；没用过是 null） */
  added: string;
  lastUsed: string | null;
  today: SharingUsage;
}

/** 一个别的程序用得上的模型：name 是请求里 model 写的名字；kind 是干什么的（embedding 算向量、transcription 语音转文字，以后还会多） */
export interface SharingModel {
  name: string;
  kind: string;
}

export interface ProgramKey {
  id: string;
  key: string;
}

export interface Sharing {
  on: boolean;
  /** 别的程序填的地址（http://127.0.0.1:17862/v1） */
  address: string;
  programs: SharingProgram[];
  /** 现在别的程序用得上的模型（下好、开着的） */
  models: SharingModel[];
  /** 那个服务没开起来（端口被别的程序占着）时说为什么；开着是 null */
  error: string | null;
  /** 刚添的那个程序和它的密钥（只在添程序的回话里有） */
  added: ProgramKey | null;
}

/** 一回只改一样：打开关掉、添一个程序（写名字）、删一个程序（写编号） */
export type SharingChange = { on: boolean } | { add: string } | { remove: string };

const isText = (value: unknown): value is string => typeof value === 'string';
const isModel = (value: unknown): value is SharingModel => isFields(value) && isText(value.name) && isText(value.kind);

export function parseProgramKey(body: unknown): ProgramKey | null {
  return isFields(body) && isText(body.id) && isText(body.key) ? { id: body.id, key: body.key } : null;
}

function parseProgram(body: unknown): SharingProgram | null {
  if (!isFields(body) || !isText(body.id) || !isText(body.name) || !isText(body.added)) return null;
  if (body.last_used !== undefined && body.last_used !== null && !isText(body.last_used)) return null;
  const today = body.today;
  if (!isFields(today) || !isCount(today.requests) || !isCount(today.texts) || !isCount(today.seconds)) return null;
  return {
    id: body.id,
    name: body.name,
    added: body.added,
    lastUsed: body.last_used ?? null,
    today: { requests: today.requests, texts: today.texts, seconds: today.seconds },
  };
}

export function parseSharing(body: unknown): Sharing | null {
  if (!isFields(body) || typeof body.on !== 'boolean' || !isText(body.address)) return null;
  if (!Array.isArray(body.programs) || !Array.isArray(body.models) || !body.models.every(isModel)) return null;
  if (body.error !== undefined && body.error !== null && !isText(body.error)) return null;
  const programs = body.programs.map(parseProgram);
  if (programs.some((one) => one === null)) return null;
  const added = body.added === undefined || body.added === null ? null : parseProgramKey(body.added);
  if (body.added && !added) return null;
  return {
    on: body.on,
    address: body.address,
    programs: programs as SharingProgram[],
    models: body.models.map(({ name, kind }) => ({ name, kind })),
    error: body.error ?? null,
    added,
  };
}
