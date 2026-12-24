// 在知识库里找一句话。模型还没起好时先摆按字找到的，马上带 wait 再问，回来换上；后台补装组件时要等几分钟，就接着问。
// 正看着时知识库变了不重找（列着的几行不自己跳，也不把模型又叫起来），离开再回来才重找一遍。
import type { KnowledgeFound, Result, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { memoryYieldText } from '../../shared';
import { contentChanged, type Ask, type Asked } from './asked';

export interface Find extends Omit<Ask<KnowledgeFound>, 'patch'> {
  /** 不要这一份了 */
  close(): void;
}

const some = ({ topics, claims, entries }: KnowledgeFound) => topics.length + claims.length + entries.length > 0;

export function createFind(shell: Pick<Shell, 'subscribe'>, ask: (wait: boolean) => Promise<Result<KnowledgeFound>>): Find {
  let state: Asked<KnowledgeFound> = { phase: 'loading' };
  /** 第几回找：又找了一回，前一回的回话作废 */
  let turn = 0;
  /** 下次有人看时重找：看着的时候知识库变过，或者等到一半没人看了 */
  let stale = false;
  /** 最后一回没要到 */
  let broken = false;
  const listeners = new Set<() => void>();
  const set = (next: Asked<KnowledgeFound>) => {
    state = next;
    for (const listener of listeners) listener();
  };

  async function run() {
    const mine = ++turn;
    broken = false;
    // 上一回没要到的，再找时先回到「正在找」
    if (state.phase === 'failed') set({ phase: 'loading' });
    const before = state.phase === 'ready' && some(state.value) ? state.value : null;
    let told = false;
    const heard = (found: KnowledgeFound) => {
      if (found.paused && !told) showToast(memoryYieldText(found.paused), { icon: 'info' });
      told ||= found.paused !== null;
    };
    let result = await ask(false);
    while (mine === turn && result.ok && result.value.thinking) {
      heard(result.value);
      // 已经摆着结果的不换成只按字的那一份：同一行会跳走再回来
      set({ phase: 'ready', value: before ? { ...before, thinking: true } : { ...result.value, wordsOnly: true } });
      if (!listeners.size) {
        stale = true;
        return;
      }
      result = await ask(true);
    }
    if (mine !== turn) return;
    if (result.ok) {
      heard(result.value);
      return set({ phase: 'ready', value: result.value });
    }
    broken = true;
    // 已经摆着几行的留着；一行都没有的说没要到，不能说成「没有找到」
    if (state.phase === 'ready' && some(state.value)) set({ phase: 'ready', value: { ...state.value, thinking: false } });
    else set({ phase: 'failed', offline: result.reason === 'offline', message: result.message });
  }

  let online: boolean | null = null;
  const close = shell.subscribe((event) => {
    if (event.type === 'kb' && contentChanged(event.ids)) stale = true;
    if (event.type === 'agent') {
      if (event.online && online === false && broken) {
        if (listeners.size) void run();
        else stale = true;
      }
      online = event.online;
    }
  });
  void run();
  return {
    get: () => state,
    subscribe(listener) {
      listeners.add(listener);
      if (stale) {
        stale = false;
        void run();
      }
      return () => void listeners.delete(listener);
    },
    again: () => void run(),
    close() {
      turn += 1;
      close();
    },
  };
}
