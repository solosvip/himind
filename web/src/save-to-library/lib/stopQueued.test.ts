import { describe, expect, it } from 'vitest';
import type { ExtractJob } from '../../bridge';
import { stopQueued } from './stopQueued';

const job = (id: string, state: ExtractJob['state']) => ({ id, state }) as ExtractJob;

describe('排着的几件一起停', () => {
  it('从排在最后的往前停，正在做的、做完的不动', async () => {
    const jobs = [job('1', 'splitting'), job('2', 'queued'), job('3', 'queued'), job('4', 'done')];
    const asked: string[] = [];
    expect(await stopQueued(() => jobs, async (id) => (asked.push(id), true))).toBe(0);
    expect(asked).toEqual(['3', '2']);
  });

  it('停的当中轮到了的那一件不动', async () => {
    let jobs = [job('2', 'queued'), job('3', 'queued')];
    const asked: string[] = [];
    await stopQueued(
      () => jobs,
      async (id) => {
        asked.push(id);
        jobs = [job('2', 'reading'), job('3', 'canceled')];
        return true;
      },
    );
    expect(asked).toEqual(['3']);
  });

  it('没停成的数出来', async () => {
    const jobs = [job('2', 'queued'), job('3', 'queued')];
    expect(await stopQueued(() => jobs, async () => false)).toBe(2);
  });
});
