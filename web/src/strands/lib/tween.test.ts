import { describe, expect, it } from 'vitest';
import { POINTS } from './curve';
import { EMPTY_SCENE, movedScene, type Dot, type Leaf, type Scene, type Strand } from './scene';
import { ease, origins, pairUp } from './tween';

const path = (x: number) => Array.from({ length: POINTS }, (_, i) => [x, i * 10]).flat();
const strand = (key: string, kin: string[], more: Partial<Strand> = {}): Strand => ({ key, kin, path: path(0), ink: [0, 0, 0], width: 1, alpha: 1, ...more });
const leaf = (key: string, under: string[] = [], more: Partial<Leaf> = {}): Leaf => {
  return { key, under, x: 0, y: 0, radius: 10, turn: 0, fill: [0, 0, 0], vein: 0.3, alpha: 1, ...more };
};
const dot = (key: string, more: Partial<Dot> = {}): Dot => ({ key, x: 0, y: 0, radius: 2, fill: [0, 0, 0], alpha: 1, ...more });
const scene = (more: Partial<Scene>): Scene => ({ ...EMPTY_SCENE, ...more });

describe('换一页，一根线从哪来', () => {
  it('两页都有的那根，从自己原来的位置走过去', () => {
    const [a, b] = [strand('a', ['冲煮']), strand('b', ['冲煮'])];
    const found = origins([strand('b', ['冲煮']), strand('a', ['冲煮'])], [a, b]);
    expect(found.get(a)!.key).toBe('a');
    expect(found.get(b)!.key).toBe('b');
  });

  it('新出现的，先找同一个主题的线，没有才找同一个分支的', () => {
    const before = [strand('1', ['手冲发酸', '冲煮', '咖啡']), strand('2', ['水温', '冲煮', '咖啡']), strand('3', ['拉花', '奶咖', '咖啡'])];
    const [same, cousin, stranger] = [strand('x', ['水温', '冲煮', '咖啡']), strand('y', ['磨豆', '奶咖', '咖啡']), strand('z', ['链条', '保养', '骑行'])];
    const found = origins(before, [same, cousin, stranger]);
    expect(found.get(same)!.key).toBe('2');
    expect(found.get(cousin)!.key).toBe('3');
    expect(found.get(stranger)).toBeUndefined();
  });

  it('一根散成好几根时，照次序匀着分，不全从同一根里出来', () => {
    const before = ['1', '2', '3', '4'].map((key) => strand(key, ['咖啡']));
    const after = Array.from({ length: 8 }, (_, i) => strand(`n${i}`, ['咖啡']));
    const found = origins(before, after);
    expect(after.map((one) => found.get(one)!.key)).toEqual(['1', '1', '2', '2', '3', '3', '4', '4']);
  });

  it('点名亮着的那几根先接', () => {
    const before = [strand('1', ['水温']), strand('2', ['水温'], { lit: true })];
    const [next] = [strand('x', ['水温'])];
    expect(origins(before, [next]).get(next)!.key).toBe('2');
  });
});

describe('一页里的每样东西都有去处', () => {
  const how = (pairs: ReturnType<typeof pairUp>) => pairs.strands.map((pair) => `${pair.how}:${pair.from.key}→${pair.to.key}`);

  it('走过去、分出来、并回去、走掉，各是各的', () => {
    const from = scene({ strands: [strand('a', ['水温']), strand('b', ['水温']), strand('走掉', ['骑行'])] });
    const to = scene({ strands: [strand('a', ['水温']), strand('新', ['水温'])] });
    const said = how(pairUp(from, to));
    expect(said).toContain('move:a→a');
    expect(said).toContain('leave:走掉→走掉');
    expect(said.filter((one) => one.startsWith('split:') || one.startsWith('move:'))).toHaveLength(2);
    // 两页的线都用上了，没有哪根凭空没了
    const used = new Set(pairUp(from, to).strands.flatMap((pair) => [pair.from.key, pair.to.key]));
    for (const key of ['a', 'b', '走掉', '新']) expect(used).toContain(key);
  });

  it('第一次打开没有前一页：全从头长出来', () => {
    const pairs = pairUp(EMPTY_SCENE, scene({ strands: [strand('a', ['水温'])], leaves: [leaf('叶')] }));
    expect(pairs.strands.map((pair) => pair.how)).toEqual(['grow']);
    expect(pairs.leaves[0]!.from.radius).toBe(0);
    expect(pairs.leaves[0]!.to.radius).toBe(10);
  });

  it('走进去时，走掉的从走进去那一点往外退', () => {
    const away = (x: number, y: number) => [x * 2, y * 2] as const;
    const from = scene({ strands: [strand('走掉', ['骑行'], { path: path(50) })], dots: [dot('点', { x: 30, y: 40 })] });
    const pairs = pairUp(from, EMPTY_SCENE, { away });
    expect(pairs.strands[0]!.end[0]).toBe(100);
    expect(pairs.dots[0]!.to).toMatchObject({ x: 60, y: 80, alpha: 0 });
  });

  it('一片叶子散成它底下的几片，退回来时并回那一片', () => {
    const [whole, parts] = [leaf('下级:手冲', [], { x: 5 }), ['一', '二'].map((key) => leaf(`主题:${key}`, ['下级:手冲'], { x: 50 }))];
    const open = pairUp(scene({ leaves: [whole] }), scene({ leaves: parts }));
    expect(open.leaves.filter((pair) => pair.to.alpha === 1).map((pair) => pair.from.x)).toEqual([5, 5]);
    const back = pairUp(scene({ leaves: parts }), scene({ leaves: [whole] }));
    expect(back.leaves.filter((pair) => pair.to.alpha === 0).map((pair) => pair.to.x)).toEqual([5, 5]);
  });

  it('整幕挪到窗口里的位置，线、叶子、点一起挪', () => {
    const moved = movedScene(scene({ strands: [strand('a', [])], leaves: [leaf('叶')], dots: [dot('点')] }), 300, 20);
    expect(moved.strands[0]!.path[0]).toBe(300);
    expect(moved.leaves[0]).toMatchObject({ x: 300, y: 20 });
    expect(moved.dots[0]).toMatchObject({ x: 300, y: 20 });
  });
});

describe('快慢', () => {
  it('从 0 到 1，中间不倒退，后半程慢下来', () => {
    const steps = Array.from({ length: 21 }, (_, i) => ease(i / 20));
    expect(steps[0]).toBe(0);
    expect(steps[20]).toBe(1);
    expect(steps.every((value, i) => i === 0 || value >= steps[i - 1]!)).toBe(true);
    expect(1 - ease(0.8)).toBeLessThan(0.05);
  });
});
