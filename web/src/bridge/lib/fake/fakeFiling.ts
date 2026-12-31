// 假外框里自动放分类那几样（快速决策和技能第 12、13 张，照后台 app/Sources/Agent/Window/FilingRoutes.swift 回）：
// 检查经 window.__fakeShell.filing 摆哪几条没问通、为什么；点了重试就清空，说这几条变了。
// 「可能是」哪几个由检查用 mark 摆（maybe_categories）；说「不是」就从那一条上拿掉，撤销放回来。
import { REFUSE_PATH, RETRY_FILING_PATH, STUCK_PATH } from '../filingProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import { fakeFinds, type FakeFindControls } from './fakeFinds';
import { fakeReasons, type FakeReasonControls } from './fakeReasons';
import type { createUndoLog } from './fakeUndo';

export interface FakeFilingControls {
  /** 没问通的那几条的编号 */
  stuck: number[];
  /** 为什么没问通 */
  problem: string;
  /** 整队停着：为什么、几点自己再试、还剩几条 */
  stopped: { stopped: string; until?: string; waiting: number } | null;
  /** 点过几回「重试」 */
  retried: number;
  /** 收藏原因（第 14 张，fakeReasons.ts） */
  reasons: FakeReasonControls;
  /** 新建分类以后找一遍（第 15 张，fakeFinds.ts） */
  finds: FakeFindControls;
}

export function fakeFiling(hooks: {
  items(): WireItem[];
  changed(ids: number[]): void;
  recordUndo: ReturnType<typeof createUndoLog>['recordCustom'];
}) {
  const reasons = fakeReasons(hooks), finds = fakeFinds(hooks);
  const controls: FakeFilingControls = { stuck: [], problem: '密钥无效或已过期', stopped: null, retried: 0, reasons: reasons.controls, finds: finds.controls };
  return {
    controls,
    answer(method: string, path: string, body?: string): FakeReply | null {
      if (path === STUCK_PATH && method === 'GET') {
        const items = hooks.items().filter((one) => controls.stuck.includes(one.id) && !one.trashed);
        return { status: 200, body: { items, ...(items.length ? { problem: controls.problem } : {}), ...controls.stopped } };
      }
      if (path === RETRY_FILING_PATH && method === 'POST') {
        const retried = controls.stuck;
        controls.stuck = [];
        controls.stopped = null;
        controls.retried += 1;
        hooks.changed(retried);
        return { status: 200, body: { retried } };
      }
      if (path === REFUSE_PATH && method === 'POST') {
        const { id, category } = JSON.parse(body ?? '{}') as { id?: number; category?: number };
        if (!id || !category) return { status: 400, body: { error: 'id 要收藏的编号，category 要分类的编号' } };
        const item = hooks.items().find((one) => one.id === id);
        const was = item?.maybe_categories ?? [];
        if (!item || !was.includes(category)) return { status: 200, body: { changed: [], undo: null } };
        item.maybe_categories = was.filter((one) => one !== category);
        hooks.changed([id]);
        const undo = hooks.recordUndo((now) => ({
          items: now.items.map((one) => (one.id === id ? { ...one, maybe_categories: was } : one)),
          changed: [id],
        }));
        return { status: 200, body: { changed: [id], undo } };
      }
      return reasons.answer(method, path, body) ?? finds.answer(method, path, body);
    },
  };
}
