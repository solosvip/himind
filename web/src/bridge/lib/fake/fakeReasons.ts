// 假外框里的收藏原因（快速决策和技能第 14 张，照后台 app/Sources/Agent/Window/ReasonRoutes.swift 回）：
// 检查经 window.__fakeShell.filing.reasons 看原因表、改让不让 AI 填；哪一条记着哪几个用 mark 摆（reasons）。
import { FILLING_PATH, MARK_REASON_PATH, MAX_REASON, ORDER_REASONS_PATH, REASONS_PATH, REMOVE_REASON_PATH, RENAME_REASON_PATH } from '../reasonProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import type { createUndoLog } from './fakeUndo';

export interface FakeReasonControls {
  table: { id: number; name: string }[];
  filling: boolean;
  /** 还要同意发给谁；null 是不用问 */
  toAgree: string | null;
}

const FIRST = ['写作参考', '照着做', '好工具', '长知识', '选题灵感', '好看', '有共鸣'];

export function fakeReasons(hooks: {
  items(): WireItem[];
  changed(ids: number[]): void;
  recordUndo: ReturnType<typeof createUndoLog>['recordCustom'];
}) {
  const controls: FakeReasonControls = { table: FIRST.map((name, n) => ({ id: n + 1, name })), filling: true, toAgree: null };
  let last = FIRST.length;
  const using = (id: number) => hooks.items().filter((one) => !one.trashed && one.reasons?.includes(id)).length;
  const wire = (one: { id: number; name: string }) => ({ ...one, items: using(one.id) });
  const all = (): FakeReply => ({
    status: 200,
    body: { reasons: controls.table.map(wire), filling: controls.filling, ...(controls.toAgree ? { to_agree: controls.toAgree } : {}) },
  });
  const refuse = (status: number, error: string): FakeReply => ({ status, body: { error } });
  const sorted = (ids: number[]) => controls.table.map((one) => one.id).filter((id) => ids.includes(id));
  const naming = (raw: string | undefined, except?: number): string | FakeReply => {
    const name = (raw ?? '').trim();
    if (!name) return refuse(400, '原因不能为空');
    if (name.length > MAX_REASON) return refuse(400, `原因最多 ${MAX_REASON} 个字`);
    return controls.table.some((one) => one.name === name && one.id !== except) ? refuse(409, `已有原因「${name}」`) : name;
  };
  /** 撤销时把这几条的原因改回 was */
  const back = (was: ReadonlyMap<number, number[]>, table = controls.table) =>
    hooks.recordUndo((now) => {
      controls.table = table;
      return { items: now.items.map((one) => (was.has(one.id) ? { ...one, reasons: was.get(one.id) } : one)), changed: [...was.keys()] };
    });

  return {
    controls,
    answer(method: string, path: string, body?: string): FakeReply | null {
      if (path === REASONS_PATH && method === 'GET') return all();
      if (method !== 'POST') return null;
      const sent = JSON.parse(body || '{}') as { id?: number; name?: string; ids?: number[]; reason?: number; add?: boolean; on?: boolean; agree?: boolean };
      const table = controls.table;
      const one = table.find((each) => each.id === sent.id);
      if (path === REASONS_PATH || path === RENAME_REASON_PATH) {
        const name = naming(sent.name, sent.id);
        if (typeof name !== 'string') return name;
        if (path === RENAME_REASON_PATH) {
          if (!one) return refuse(404, '此原因不存在，可能已被删除');
          controls.table = table.map((each) => (each === one ? { ...one, name } : each));
          return { status: 200, body: wire({ ...one, name }) };
        }
        const made = { id: ++last, name };
        controls.table = [...table, made];
        return { status: 200, body: { ...wire(made), undo: back(new Map(), table) } };
      }
      if (path === REMOVE_REASON_PATH) {
        if (!one) return refuse(404, '此原因不存在，可能已被删除');
        const had = hooks.items().filter((each) => each.reasons?.includes(one.id));
        const was = new Map(had.map((each) => [each.id, each.reasons ?? []]));
        for (const each of had) each.reasons = each.reasons?.filter((id) => id !== one.id);
        controls.table = table.filter((each) => each !== one);
        hooks.changed([...was.keys()]);
        return { status: 200, body: { changed: [...was.keys()], undo: back(was, table) } };
      }
      if (path === ORDER_REASONS_PATH) {
        if (sent.ids?.length !== table.length) return refuse(409, '原因已有变动，请重新排序');
        controls.table = sent.ids.flatMap((id) => table.find((each) => each.id === id) ?? []);
        return all();
      }
      if (path === MARK_REASON_PATH) {
        const item = hooks.items().find((each) => each.id === sent.id);
        const was = item?.reasons ?? [];
        if (!item || !sent.reason || was.includes(sent.reason) === sent.add) return { status: 200, body: { changed: [], undo: null } };
        item.reasons = sorted(sent.add ? [...was, sent.reason] : was.filter((id) => id !== sent.reason));
        hooks.changed([item.id]);
        return { status: 200, body: { changed: [item.id], undo: back(new Map([[item.id, was]])) } };
      }
      if (path === FILLING_PATH) {
        if (sent.on && controls.toAgree && !sent.agree) return refuse(409, '填写收藏原因会把原因的名称一起发给它，需要你先同意');
        if (sent.on) controls.toAgree = null;
        controls.filling = sent.on === true;
        return all();
      }
      return null;
    },
  };
}
