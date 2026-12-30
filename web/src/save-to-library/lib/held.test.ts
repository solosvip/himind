import { describe, expect, it } from 'vitest';
import type { WindowShell } from '../../bridge';
import { createHeld } from './held';

describe('一次存入太多，等着确认', () => {
  it('同一批只说一回；定下来以后再来一批，再说（防：每存一条弹一回）', async () => {
    let hear: (event: unknown) => void = () => {};
    let held = 0;
    const said: number[] = [];
    const shell = {
      subscribe: (listen: (event: unknown) => void) => ((hear = listen), () => (hear = () => {})),
      study: { state: async () => ({ ok: true, value: { held } }) },
    } as unknown as WindowShell;
    const stop = createHeld(shell, (count) => said.push(count));
    const now = async (count: number, ids: string[] = ['j-study']) => {
      held = count;
      hear({ type: 'kb', ids });
      await Promise.resolve().then(() => Promise.resolve());
    };
    await now(200);
    await now(210);
    expect(said).toEqual([200]);
    await now(0);
    await now(35, ['n0000000001']);
    expect(said, '别的动了不问').toEqual([200]);
    await now(35);
    expect(said).toEqual([200, 35]);
    stop();
    await now(0);
    await now(50);
    expect(said).toEqual([200, 35]);
  });
});
