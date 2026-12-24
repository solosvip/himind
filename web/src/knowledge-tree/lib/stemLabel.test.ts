// 树上一根茎读屏念什么（工单 03「读屏能念出每片叶子的名字」）
import { describe, expect, it } from 'vitest';
import { stemLabel } from './stemLabel';

const stem = (name: string, leaves: readonly string[], single = false) => ({ name, single, leaves: leaves.map((one) => ({ name: one })) });

describe('一根茎读屏念什么', () => {
  it('几片叶子的：念它自己的名字和每一片，从最上面那片念起，和小卡里的名单一样', () => {
    expect(stemLabel(stem('冲煮', ['水温', '磨豆', '闷蒸']), '咖啡', '个主题')).toBe('冲煮：闷蒸、磨豆、水温');
  });

  it('叶子多的只念八片，后面说一共多少（防：停在一根茎上念半分钟）', () => {
    const many = Array.from({ length: 20 }, (_, i) => `第${i + 1}片`);
    expect(stemLabel(stem('冲煮', many), '咖啡', '个主题')).toBe('冲煮：第20片、第19片、第18片、第17片、第16片、第15片、第14片、第13片等 20 个主题');
  });

  it('正好八片的全念，不说「等」', () => {
    expect(stemLabel(stem('冲煮', ['一', '二', '三', '四', '五', '六', '七', '八']), '咖啡', '个主题')).toBe('冲煮：八、七、六、五、四、三、二、一');
  });

  it('只有一片叶子的只念那一片：点下去进的就是它', () => {
    expect(stemLabel(stem('冲煮', ['水温']), '咖啡', '个主题')).toBe('水温');
  });

  it('一根茎就是一个主题的，几片叶子是它的几个方面，名字只念一遍', () => {
    expect(stemLabel(stem('水温', ['水温', '水温', '水温'], true), '咖啡', '个方面')).toBe('水温');
  });

  it('窗口窄、一根主干一根茎时，茎自己没有名字：念主干的（防：读屏停在上面什么都不念）', () => {
    expect(stemLabel(stem('', ['冲煮', '器具']), '咖啡', '个分支')).toBe('咖啡：器具、冲煮');
  });
});
