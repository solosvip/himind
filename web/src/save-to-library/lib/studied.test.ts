import { describe, expect, it } from 'vitest';
import type { Shell, Update } from '../../bridge';
import { createStudied, studiedSaid, turnsOf } from './studied';

const step = (id: string, name: string) => ({ what: 'add' as const, topic: { id, name, path: [] }, text: '新增 1 句' });
const row = (patch: Partial<Update> = {}): Update =>
  ({ id: 'r0000000001', at: '2026-12-30T01:00:00Z', by: 'ai', item: { title: '笔记' }, canUndo: true, did: [step('n1', '手冲咖啡')], ...patch }) as Update;

describe('himind 自己读完一条，说写到了哪', () => {
  it('一页写名字；几页写头一页和一共几页，同一页动了几处只算一页', () => {
    expect(studiedSaid(row())).toEqual({ text: '已补充到「手冲咖啡」', topic: 'n1' });
    const three = [step('n1', '手冲咖啡'), step('n2', '小林'), step('n1', '手冲咖啡'), step('n3', '滤纸')];
    expect(studiedSaid(row({ did: three }))).toEqual({ text: '已补充到「手冲咖啡」等 3 页', topic: 'n1' });
  });
  it('用户自己改的、撤回了的、不是哪条收藏来的、一样都没写的不说', () => {
    expect(studiedSaid(row({ by: 'user' }))).toBeNull();
    expect(studiedSaid(row({ undoneAt: '2026-12-30T02:00:00Z' }))).toBeNull();
    expect(studiedSaid(row({ item: undefined } as unknown as Partial<Update>))).toBeNull();
    expect(studiedSaid(row({ did: [] }))).toBeNull();
  });
  it('只认带着这一回的号的那种变化', () => {
    expect(turnsOf(['n1', 'r0000000001', 'e2'])).toEqual(['r0000000001']);
    expect(turnsOf(undefined)).toEqual([]);
  });
  it('变了才去问，照号找那一回；停了不再说', async () => {
    let tell: Parameters<Shell['subscribe']>[0] = () => {};
    let asked = 0;
    const said: string[] = [];
    const recent = async () => {
      asked += 1;
      return { ok: true as const, value: { total: 2, offset: 0, rows: [row({ id: 'r9', did: [step('n9', '别的')] }), row()] } };
    };
    const shell = { subscribe: (hear: typeof tell) => ((tell = hear), () => {}), knowledge: { recent } } as unknown as Parameters<typeof createStudied>[0];
    const off = createStudied(shell, (text) => said.push(text));
    tell({ type: 'kb', ids: ['n1'] });
    tell({ type: 'kb' });
    expect(asked).toBe(0);
    tell({ type: 'kb', ids: ['n1', 'r0000000001'] });
    await new Promise((resolve) => setTimeout(resolve));
    expect([asked, said]).toEqual([1, ['已补充到「手冲咖啡」']]);
    tell({ type: 'kb', ids: ['r0000000001'] });
    off();
    await new Promise((resolve) => setTimeout(resolve));
    expect(said).toHaveLength(1);
  });
});
