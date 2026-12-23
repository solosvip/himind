// 假外框的侧栏底部任务（第 1 段第 34 张工单，taskProtocol.ts；照新原型 状态.js 的 retry）：收藏上写着 proc（running 还在整理、failed 抓取失败）的就是任务。
// 重新抓取：先标成还在整理、说这几条变了，过一会儿整理好（拿掉 proc），再说一声。只在网址后面加 ?sources=all 时有。
import { RETRY_ITEMS_PATH, TASKS_PATH } from '../taskProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import { later } from './pace';

export interface FakeTasksHooks {
  items(): WireItem[];
  setItems(items: WireItem[]): void;
  changed(ids: number[]): void;
}

const without = ({ proc: _, ...rest }: WireItem): WireItem => rest;

export function fakeTasks(hooks: FakeTasksHooks) {
  const live = () => hooks.items().filter((one) => !one.trashed);
  return {
    answer(method: string, path: string, raw: string | undefined): FakeReply | null {
      if (path === TASKS_PATH) {
        if (method !== 'GET') return { status: 405, body: { error: `${path} 不收 ${method}` } };
        return { status: 200, body: { running: live().filter((one) => one.proc === 'running'), failed: live().filter((one) => one.proc === 'failed') } };
      }
      if (path !== RETRY_ITEMS_PATH) return null;
      if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
      let ids: unknown;
      try {
        ids = (JSON.parse(raw ?? '') as { ids?: unknown }).ids;
      } catch {
        ids = null;
      }
      if (!Array.isArray(ids)) return { status: 400, body: { error: 'ids 要几条的编号' } };
      const picked = hooks.items().filter((one) => ids.includes(one.id) && one.proc === 'failed').map((one) => one.id);
      hooks.setItems(hooks.items().map((one) => (picked.includes(one.id) ? { ...one, proc: 'running' as const } : one)));
      if (picked.length) {
        later('retryItems', () => {
          hooks.setItems(hooks.items().map((one) => (picked.includes(one.id) ? without(one) : one)));
          hooks.changed(picked);
        });
        setTimeout(() => hooks.changed(picked), 0);
      }
      return { status: 200, body: { retried: picked } };
    },
  };
}
