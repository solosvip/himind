// 「新建分类以后找一遍」那几件事的状态（快速决策和技能第 15 张）：一个窗口只有这一份，尚未归类最上面、分类那一页的那一块都看它，
// 一处点了「查找」「不用」「停止」，另一处跟着变（2026-12-15 用户定：两处联动，一处选了另一处不再问）。
// 只在那一块画在页面上时才听后台、问后台（别的页不多问一回，标个读过也不跟着重问）：
// 画上去时问一回在找什么、发给谁（给「快速决策」选模型在设置里，选好回到列表就看得到）；后台说哪条变了（每问完一条都说）、
// 分类名单变了、重新连上时再问。换页时上一页那块先撤、这一页那块再画，状态留着，到了这一页先照旧画、再问一回。
import { useEffect, useSyncExternalStore } from 'react';
import type { Find, Shell, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { recipientOf } from '../../settings';

export interface Finds {
  finds: Find[];
  /** 给「快速决策」选的那个发给谁；没选是 null：等着点的那一块不出现（点了也找不了） */
  recipient: string | null;
  /** 正在等后台回话的那一下（start1,2、stop1、close1） */
  busy: string | null;
  start(ids: number[]): void;
  stop(id: number): void;
  close(ids: number[]): void;
}

type State = Pick<Finds, 'finds' | 'recipient' | 'busy'>;

interface Store {
  state: State;
  listeners: Set<() => void>;
  /** 页面上画着几块 */
  users: number;
  /** 听着后台时，不听了的办法 */
  off?: () => void;
  /** 后台每问完一条就说一声，说得比回话快时，不能只认最后问的那一回（那样一直在找时一直不动），认回来的里面最新的那一回 */
  turn: number;
  shown: number;
}

const stores = new WeakMap<WindowShell, Store>();

function storeOf(shell: WindowShell): Store {
  let store = stores.get(shell);
  if (!store) {
    store = { state: { finds: [], recipient: null, busy: null }, listeners: new Set(), users: 0, turn: 0, shown: 0 };
    stores.set(shell, store);
  }
  return store;
}

function set(store: Store, change: Partial<State>) {
  store.state = { ...store.state, ...change };
  for (const listener of store.listeners) listener();
}

function ask(shell: WindowShell, store: Store) {
  const mine = ++store.turn;
  void shell.filing.finds.list().then((result) => {
    if (!store.users || mine <= store.shown || !result.ok) return;
    store.shown = mine;
    set(store, { finds: result.value });
  });
}

function askRecipient(shell: WindowShell, store: Store) {
  void shell.ai.list().then((result) => {
    if (!store.users || !result.ok) return;
    const id = result.value.uses.quickDecide;
    set(store, { recipient: id ? recipientOf(result.value, id) : null });
  });
}

/** 画上去一块：第一块画上去时开始听后台；最后一块撤了就不听了 */
function join(shell: WindowShell, store: Store) {
  store.users += 1;
  if (store.users === 1) {
    store.off = shell.subscribe((event) => {
      if (event.type === 'changed' || event.type === 'categories') ask(shell, store);
      if (event.type === 'agent' && event.online) (ask(shell, store), askRecipient(shell, store));
    });
    ask(shell, store);
  }
  askRecipient(shell, store);
  return () => {
    store.users -= 1;
    if (store.users) return;
    store.off?.();
    store.off = undefined;
  };
}

export function useFinds(shell: WindowShell): Finds {
  const store = storeOf(shell);
  const state = useSyncExternalStore(
    (listener) => {
      store.listeners.add(listener);
      return () => store.listeners.delete(listener);
    },
    () => store.state,
  );
  useEffect(() => join(shell, store), [shell, store]);

  const act = async (key: string, run: () => ReturnType<Shell['filing']['finds']['list']>) => {
    set(store, { busy: key });
    const result = await run();
    set(store, { busy: null });
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，请稍后重试' : result.message, { icon: 'alert' });
    // 点了以后那一回比后台说的新：之前问出去、还没回来的不再认
    store.shown = ++store.turn;
    set(store, { finds: result.value });
  };
  return {
    ...state,
    start: (ids) => void act(`start${ids.join()}`, () => shell.filing.finds.start(ids)),
    stop: (id) => void act(`stop${id}`, () => shell.filing.finds.stop([id])),
    close: (ids) => void act(`close${ids.join()}`, () => shell.filing.finds.close(ids)),
  };
}
