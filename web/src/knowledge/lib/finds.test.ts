import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { KnowledgeFound, Result, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { createFind } from './finds';

vi.mock('../../parts', async (original) => ({ ...(await original<typeof import('../../parts')>()), showToast: vi.fn() }));
beforeEach(() => vi.mocked(showToast).mockClear());

type Listener = Parameters<Shell['subscribe']>[0];

/** 一个假后台：每问一回记下带没带 wait，什么时候回、回什么由检查说了算 */
function backend() {
  const asked: { wait: boolean; reply(result: Result<KnowledgeFound>): void }[] = [];
  let listener: Listener = () => {};
  return {
    asked,
    shell: { subscribe: (one: Listener) => ((listener = one), () => (listener = () => {})) },
    ask: (wait: boolean) => new Promise<Result<KnowledgeFound>>((reply) => asked.push({ wait, reply })),
    say: (event: Parameters<Listener>[0]) => listener(event),
    async reply(i: number, result: Result<KnowledgeFound>) {
      asked[i]!.reply(result);
      // 回话到了以后，要不要接着问还隔几个微任务
      for (let n = 0; n < 4; n++) await Promise.resolve();
    },
  };
}

const topic = (name: string) => ({ id: `n${name}`, name, line: null, path: [] });
const found = (names: string[], more: Partial<KnowledgeFound> = {}): Result<KnowledgeFound> => ({
  ok: true,
  value: { topics: names.map(topic), claims: [], entries: [], thinking: false, wordsOnly: false, near: false, paused: null, ...more },
});
const gone: Result<KnowledgeFound> = { ok: false, reason: 'offline', message: '无法连接后台' };

function look() {
  const back = backend();
  const find = createFind(back.shell, back.ask);
  const leave = find.subscribe(() => {});
  const names = () => {
    const now = find.get();
    return now.phase === 'ready' ? now.value.topics.map((one) => one.name) : now.phase;
  };
  const flags = () => {
    const now = find.get();
    return now.phase === 'ready' ? [now.value.thinking, now.value.wordsOnly] : now.phase;
  };
  return { back, find, leave, names, flags };
}

describe('在知识库里找一句话', () => {
  it('模型起好了的：问一回就是全部', async () => {
    const { back, names, flags } = look();
    expect(names()).toBe('loading');
    await back.reply(0, found(['手冲发酸怎么调']));
    expect([names(), flags(), back.asked.map((one) => one.wait)]).toEqual([['手冲发酸怎么调'], [false, false], [false]]);
  });

  it('模型还没起好：先摆按字找到的，马上带 wait 再问，回来换上；后台补装组件时还没好就接着问', async () => {
    const { back, names, flags } = look();
    await back.reply(0, found(['手冲发酸怎么调'], { thinking: true }));
    expect([names(), flags()]).toEqual([['手冲发酸怎么调'], [true, true]]);
    await back.reply(1, found(['手冲发酸怎么调'], { thinking: true }));
    await back.reply(2, found(['水温多少合适', '手冲发酸怎么调']));
    expect([names(), flags()]).toEqual([['水温多少合适', '手冲发酸怎么调'], [false, false]]);
    expect(back.asked.map((one) => one.wait)).toEqual([false, true, true]);
  });

  it('同一句再找一回时模型又睡着了：原来那些留着，不先换成只按字的（防：同一行跳走再回来）', async () => {
    const { back, find, names, flags } = look();
    await back.reply(0, found(['水温多少合适', '手冲发酸怎么调']));
    find.again();
    await back.reply(1, found(['手冲发酸怎么调'], { thinking: true }));
    expect([names(), flags()]).toEqual([['水温多少合适', '手冲发酸怎么调'], [true, false]]);
  });

  it('又找了一回，前一回的回话作废', async () => {
    const { back, find, names } = look();
    find.again();
    await back.reply(1, found(['新的']));
    await back.reply(0, found(['旧的']));
    expect(names()).toEqual(['新的']);
  });

  it('等到一半断了：按字找到的留着、说清只按了字；一行都没有的说没要到，不说成「没有找到」；连上再找一遍', async () => {
    const { back, names, flags } = look();
    back.say({ type: 'agent', online: true });
    await back.reply(0, found(['手冲发酸怎么调'], { thinking: true }));
    await back.reply(1, gone);
    expect([names(), flags()]).toEqual([['手冲发酸怎么调'], [false, true]]);
    back.say({ type: 'agent', online: false });
    back.say({ type: 'agent', online: true });
    expect(back.asked).toHaveLength(3);

    const empty = look();
    await empty.back.reply(0, found([], { thinking: true }));
    await empty.back.reply(1, gone);
    expect(empty.find.get()).toEqual({ phase: 'failed', offline: true, message: '无法连接后台' });
  });

  it('正看着时知识库变了不重找，离开再回来才重找；拆解进度那种不算', async () => {
    const { back, find, leave, names } = look();
    await back.reply(0, found(['手冲发酸怎么调']));
    back.say({ type: 'kb', ids: ['j0000000001'] });
    leave();
    find.subscribe(() => {})();
    expect(back.asked).toHaveLength(1);
    back.say({ type: 'kb', ids: ['n0000000301'] });
    expect(back.asked).toHaveLength(1);
    find.subscribe(() => {});
    expect([back.asked.length, names()]).toEqual([2, ['手冲发酸怎么调']]);
  });

  it('等模型的时候没人看了：不接着问，回来再找一遍', async () => {
    const { back, find, leave } = look();
    leave();
    await back.reply(0, found([], { thinking: true }));
    expect(back.asked).toHaveLength(1);
    find.subscribe(() => {});
    expect(back.asked.map((one) => one.wait)).toEqual([false, false]);
  });

  it('别的活让了路：一回只说一次', async () => {
    const { back, find } = look();
    await back.reply(0, found([], { thinking: true, paused: '转写' }));
    await back.reply(1, found(['手冲发酸怎么调'], { paused: '转写' }));
    expect(vi.mocked(showToast)).toHaveBeenCalledTimes(1);
    expect(vi.mocked(showToast).mock.calls[0]![0]).toContain('转写已暂停');
    find.again();
    await back.reply(2, found(['手冲发酸怎么调'], { paused: '转写' }));
    expect(vi.mocked(showToast)).toHaveBeenCalledTimes(2);
  });

  it('不要了：晚到的回话不管，知识库再变也不管', async () => {
    const { back, find, names } = look();
    find.close();
    await back.reply(0, found(['手冲发酸怎么调']));
    expect(names()).toBe('loading');
  });
});
