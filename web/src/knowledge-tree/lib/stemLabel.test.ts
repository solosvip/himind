// 树上一根茎读屏念什么（工单 03「读屏能念出每片叶子的名字」）
import { describe, expect, it } from 'vitest';
import type { Holds } from './plan';
import { howMany, stemLabel } from './stemLabel';

/** holds 不写就是有几片叶子算几个主题 */
const stem = (name: string, leaves: readonly string[], { single = false, holds }: { single?: boolean; holds?: Holds } = {}) => ({
  name, single, holds: holds ?? ({ what: 'topic', count: leaves.length } as const), leaves: leaves.map((one) => ({ name: one })),
});
const numbered = (many: number) => Array.from({ length: many }, (_, i) => `第${i + 1}片`);

describe('一根茎读屏念什么', () => {
  it('几片叶子的：念它自己的名字和每一片，从最上面那片念起，和小卡里的名单一样', () => {
    expect(stemLabel(stem('冲煮', ['水温', '磨豆', '闷蒸']), '咖啡')).toBe('冲煮：闷蒸、磨豆、水温');
  });

  it('叶子多的只念八片，后面说一共多少（防：停在一根茎上念半分钟）', () => {
    expect(stemLabel(stem('冲煮', numbered(10)), '咖啡')).toBe('冲煮：第10片、第9片、第8片、第7片、第6片、第5片、第4片、第3片等 10 个主题');
  });

  it('叶子只画十二片、底下其实有二十个：说二十个（防：照画出来的叶子数，读屏少说八个）', () => {
    const spoken = stemLabel(stem('冲煮', numbered(12), { holds: { what: 'topic', count: 20 } }), '咖啡');
    expect(spoken).toBe('冲煮：第12片、第11片、第10片、第9片、第8片、第7片、第6片、第5片等 20 个主题');
  });

  it('正好八片的全念，不说「等」', () => {
    expect(stemLabel(stem('冲煮', ['一', '二', '三', '四', '五', '六', '七', '八']), '咖啡')).toBe('冲煮：八、七、六、五、四、三、二、一');
  });

  it('只有一片叶子的只念那一片：点下去进的就是它', () => {
    expect(stemLabel(stem('冲煮', ['水温']), '咖啡')).toBe('水温');
  });

  it('一根茎就是一个主题的，几片叶子是它的几个方面，名字只念一遍', () => {
    expect(stemLabel(stem('水温', ['水温', '水温', '水温'], { single: true, holds: { what: 'facet', count: 3 } }), '咖啡')).toBe('水温');
  });

  it('窗口窄、一根主干一根茎时，茎自己没有名字：念主干的（防：读屏停在上面什么都不念）', () => {
    expect(stemLabel(stem('', ['冲煮', '器具'], { holds: { what: 'branch', count: 2 } }), '咖啡')).toBe('咖啡：器具、冲煮');
  });
});

describe('一根茎底下一共几个，怎么说', () => {
  it('跟着一片叶子代表什么说：主题、方面、下级分支、分支', () => {
    const said = (['topic', 'facet', 'twig', 'branch'] as const).map((what) => howMany({ what, count: 3 }));
    expect(said).toEqual(['3 个主题', '3 个方面', '3 个下级分支', '3 个分支']);
  });
});
