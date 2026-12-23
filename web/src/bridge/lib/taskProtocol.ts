// 侧栏底部的任务（第 1 段第 34 张工单，新原型 外壳.js 的 renderFoot、行为.js 的 tasksMenu）：后台还在整理的、抓取失败的是哪几条；
// 失败的能重新抓取（回真的重抓了的那几条，抓完后台说这几条变了）。
// 这一段后台还没有处理队列（第 2 段做），只有检查里的假外框回；第 2 段接上时后台照这份给。
import { isFields, isInteger, parseItems, type Item } from './protocol';

export const TASKS_PATH = '/v1/items/tasks';
export const RETRY_ITEMS_PATH = '/v1/items/retry';

export interface Tasks {
  running: Item[];
  failed: Item[];
}

export function parseTasks(body: unknown): Tasks | null {
  if (!isFields(body)) return null;
  const running = parseItems({ items: body.running });
  const failed = parseItems({ items: body.failed });
  return running && failed ? { running, failed } : null;
}

export function parseRetried(body: unknown): number[] | null {
  return isFields(body) && Array.isArray(body.retried) && body.retried.every(isInteger) ? body.retried : null;
}
