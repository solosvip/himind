// 知识库的数据（第 1 段第 34 张工单）：整扇窗口一份——侧栏的分类和条目类型、知识库的列表、进知识库的窗口都看它。
// 外框说后几段的也露出来（Shell.later）才去要；后台说知识库变了（kb）、后台重新连上时再要一次。要不到时留着上次的。
// 打开的一条另要正文（useKbEntry）：知识库变了也再要一次（入库时两边写上了相关、撤销时又拿掉）。
import { useEffect, useState, useSyncExternalStore } from 'react';
import type { Kb, KbEntry, KbFull, Shell } from '../../bridge';

export interface KbStore {
  /** 还没要到、不露是 null */
  kb: Kb | null;
  /** 这一版露不露知识库（Shell.later） */
  shown: boolean;
  /** 新建一个分类：回建好了没有（重名、后台没开时说一声，由用的人管） */
  createDir(name: string): Promise<{ ok: true } | { ok: false; message: string }>;
  /** 照这个顺序排分类 */
  orderDirs(dirs: string[]): void;
  /** 再要一次（要开的那一条名单里还没有：刚入库、后台的「知识库变了」还没到） */
  reload(): void;
}

interface Cell {
  kb: Kb | null;
  listeners: Set<() => void>;
  ask(): void;
}

const cells = new WeakMap<Shell, Cell>();

function cellOf(shell: Shell): Cell {
  const found = cells.get(shell);
  if (found) return found;
  let asked = 0;
  const cell: Cell = {
    kb: null,
    listeners: new Set(),
    ask() {
      if (!shell.later) return;
      const mine = ++asked;
      void shell.kb.read().then((result) => {
        if (mine !== asked || !result.ok) return;
        set(result.value);
      });
    },
  };
  const set = (kb: Kb) => {
    cell.kb = kb;
    for (const listener of cell.listeners) listener();
  };
  cells.set(shell, cell);
  if (shell.later) {
    let online: boolean | null = null;
    shell.subscribe((event) => {
      if (event.type === 'kb') cell.ask();
      if (event.type === 'agent') {
        if (event.online && online === false) cell.ask();
        online = event.online;
      }
    });
    cell.ask();
  }
  return cell;
}

export function useKb(shell: Shell): KbStore {
  const cell = cellOf(shell);
  const kb = useSyncExternalStore(
    (listener) => {
      cell.listeners.add(listener);
      return () => cell.listeners.delete(listener);
    },
    () => cell.kb,
  );
  return {
    kb,
    shown: shell.later,
    async createDir(name) {
      const result = await shell.kb.createDir(name);
      if (!result.ok) return { ok: false, message: result.message };
      cell.kb = result.value;
      for (const listener of cell.listeners) listener();
      return { ok: true };
    },
    reload: () => cell.ask(),
    orderDirs(dirs) {
      // 先照新的顺序画（拖完马上就是新的位置），后台回来再换成它说的
      if (cell.kb) {
        cell.kb = { ...cell.kb, dirs };
        for (const listener of cell.listeners) listener();
      }
      void shell.kb.orderDirs(dirs).then((result) => (result.ok ? ((cell.kb = result.value), cell.listeners.forEach((l) => l())) : cell.ask()));
    },
  };
}

/** 一条摘要（列表里那样的） */
export const entryById = (kb: Kb | null, id: number | null): KbEntry | undefined => (id === null ? undefined : kb?.entries.find((one) => one.id === id));

export type EntryState = { phase: 'loading' } | { phase: 'ready'; entry: KbFull } | { phase: 'failed'; message: string };

/** 打开的那一条的正文 */
export function useKbEntry(shell: Shell, id: number): EntryState {
  const [state, setState] = useState<EntryState>({ phase: 'loading' });
  useEffect(() => {
    let alive = true;
    let asked = 0;
    const ask = () => {
      const mine = ++asked;
      void shell.kb.entry(id).then((result) => {
        if (!alive || mine !== asked) return;
        if (result.ok) setState({ phase: 'ready', entry: result.value });
        else setState((now) => (now.phase === 'ready' ? now : { phase: 'failed', message: result.message }));
      });
    };
    ask();
    const off = shell.subscribe((event) => {
      if (event.type === 'kb' || (event.type === 'agent' && event.online)) ask();
    });
    return () => {
      alive = false;
      off();
    };
  }, [shell, id]);
  return state;
}
