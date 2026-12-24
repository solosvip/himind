import { describe, expect, it } from 'vitest';
import { layoutPhotos, photoKind, photoStep, photoSteps, shownRatio, type PhotoSize, type PhotoWall } from './photoRows';

const SPEC = { gap: 16, head: 44, between: 32 };
const shot = { w: 1440, h: 900 };
const phone = { w: 1170, h: 2532 };
const square = { w: 1200, h: 1200 };
const poster = { w: 1500, h: 2000 };
/** 横竖混着的一串 */
const KINDS = [shot, square, poster, { w: 1920, h: 1080 }, phone, { w: 1611, h: 1000 }];
const mixed = (n: number): PhotoSize[] => Array.from({ length: n }, (_, i) => KINDS[(i * 7) % 6]!);

/** 一行一行：同一个 y 的算一行，从左到右 */
const linesOf = (wall: PhotoWall) => {
  const lines = new Map<number, PhotoWall['boxes']>();
  for (const box of wall.boxes) lines.set(box.y, [...(lines.get(box.y) ?? []), box]);
  return [...lines.values()].map((line) => [...line].sort((a, b) => a.x - b.x));
};
const lay = (photos: PhotoSize[], width: number, target: number) => layoutPhotos(photos, width, { target }, SPEC);

describe('图片墙一行行对齐', () => {
  it('每行左右顶到边、缝一样宽、一样高，位置都是整数点', () => {
    for (const width of [620, 1083, 1441]) {
      const lines = linesOf(lay(mixed(60), width, 280));
      expect(lines.length).toBeGreaterThan(5);
      for (const line of lines) {
        expect(line[0]!.x).toBe(0);
        expect(line.at(-1)!.x + line.at(-1)!.w).toBe(width);
        expect(new Set(line.map((box) => box.h)).size).toBe(1);
        line.slice(1).forEach((box, i) => expect(box.x - line[i]!.x - line[i]!.w).toBe(16));
        for (const box of line) expect([box.x, box.y, box.w, box.h].every(Number.isInteger)).toBe(true);
      }
    }
  });

  it('上下两行隔一条缝，不叠', () => {
    const lines = linesOf(lay(mixed(60), 1200, 280));
    lines.slice(1).forEach((line, i) => expect(line[0]!.y - lines[i]![0]!.y - lines[i]![0]!.h).toBe(16));
  });

  it('一般的图几乎不裁：露出来的比例和原图差不到 4%', () => {
    const photos = mixed(60);
    lay(photos, 1200, 280).boxes.forEach((box, i) => {
      const p = photos[i]!;
      if (box.kind === 'plain') expect(Math.abs(Math.log(box.w / box.h / (p.w / p.h)))).toBeLessThan(0.04);
    });
  });

  it('最后剩一张撑满会大得离谱：照想要的高靠左放', () => {
    const [only] = lay([poster], 1200, 280).boxes;
    expect(only).toMatchObject({ x: 0, y: 0, w: 210, h: 280 });
  });

  it('特别扁的自己占一整行，不拆散别的行', () => {
    const photos = [shot, shot, { w: 4000, h: 500 }, shot, shot, shot];
    const wall = lay(photos, 1200, 280);
    expect(wall.boxes[2]).toMatchObject({ x: 0, w: 1200, h: 150, kind: 'pano' });
    expect(wall.boxes.filter((box) => box.y === wall.boxes[2]!.y)).toHaveLength(1);
  });

  it('调小到一行里放得下了，特别扁的就和别的排在一起，不再一条横在那儿最抢眼', () => {
    const photos = [shot, shot, { w: 4000, h: 500 }, shot, shot, shot, square, square];
    const wall = lay(photos, 1200, 80);
    const beside = wall.boxes.filter((box) => box.y === wall.boxes[2]!.y);
    expect(beside.length).toBeGreaterThan(1);
    expect(wall.boxes[2]!.h).toBe(beside[0]!.h);
  });

  it('长截图只露上半截；很小的图不放大，四周留空；不知道多大的当正方形', () => {
    expect(photoKind({ w: 1170, h: 6000 })).toBe('long');
    expect(shownRatio({ w: 1170, h: 6000 })).toBe(0.625);
    expect(photoKind(phone)).toBe('plain');
    expect(shownRatio({ w: 0, h: 0 })).toBe(1);
    const small = lay([{ w: 64, h: 64 }, shot, shot], 1200, 280).boxes[0]!;
    expect(small.kind).toBe('small');
    expect(small.inner).toMatchObject({ w: small.w % 2 ? 63 : 64 });
    expect(small.inner!.x * 2 + small.inner!.w).toBe(small.w);
  });

  it('差一点点的比例归到同一档，上下两行的竖缝对得上', () => {
    expect(shownRatio({ w: 1611, h: 1000 })).toBe(1.6);
    expect(shownRatio({ w: 1700, h: 1000 })).toBe(1.7);
  });

  it('分段：各段有标题，前面多装一批，后面那一段里谁和谁一行不变', () => {
    const photos = mixed(50);
    const wall = layoutPhotos(photos, 1200, { target: 280 }, SPEC, [{ key: 'b', from: 0, to: 20 }, { key: 'a', from: 20, to: 50 }]);
    expect(wall.heads.map((one) => one.key)).toEqual(['b', 'a']);
    expect(wall.boxes[0]!.y).toBe(44);
    expect(wall.boxes[20]!.y).toBe(wall.heads[1]!.y + 44);
    expect(wall.heads[1]!.y - wall.heads[0]!.y - wall.heads[0]!.h).toBe(32);
    const alone = layoutPhotos(photos.slice(20), 1200, { target: 280 }, SPEC, [{ key: 'a', from: 0, to: 30 }]);
    expect(wall.boxes.slice(20).map((box) => ({ ...box, y: box.y - wall.heads[1]!.y }))).toEqual(alone.boxes);
  });

  it('图很少：默认那一档差不多一屏（两行太矮、三行多一截时要三行），每一档都顶满左右、行数一档比一档多', () => {
    const photos = mixed(8);
    const { list, start } = photoSteps(photos, 1088, 760, 16);
    const walls = list.map((step) => layoutPhotos(photos, 1088, step, SPEC, [{ key: 'a', from: 0, to: 8 }]));
    expect(walls[start]!.height).toBeGreaterThan(760 * 0.75);
    expect(walls[start]!.height).toBeLessThan(760 * 1.5);
    walls.forEach((wall, i) => {
      expect(wall.heads).toEqual([]);
      for (const line of linesOf(wall)) expect(line.at(-1)!.x + line.at(-1)!.w).toBe(1088);
      if (i) expect(wall.height).toBeGreaterThan(walls[i - 1]!.height);
    });
  });

  it('图多：七档，越往后越大；一张都没有也不出错', () => {
    const { list, start } = photoSteps(mixed(60), 1200, 760, 16);
    expect(list.map((step) => step.target)).toEqual([95, 135, 192, 270, 381, 540, 764]);
    expect(start).toBe(3);
    expect(layoutPhotos([], 1200, photoSteps([], 1200, 760, 16).list[0]!, SPEC)).toEqual({ boxes: [], heads: [], height: 0 });
  });

  it('方向键：左右前后一张，上下去正对着的那张，到头是 null', () => {
    const wall = lay(mixed(60), 1200, 280);
    expect(photoStep(wall, 0, 'left')).toBeNull();
    expect(photoStep(wall, 3, 'right')).toBe(4);
    expect(photoStep(wall, 0, 'up')).toBeNull();
    expect(photoStep(wall, 59, 'down')).toBeNull();
    const down = photoStep(wall, 1, 'down')!;
    const [me, to] = [wall.boxes[1]!, wall.boxes[down]!];
    expect(to.y).toBe(me.y + me.h + 16);
    const middle = me.x + me.w / 2;
    expect(to.x - 16 <= middle && middle <= to.x + to.w + 16).toBe(true);
  });
});
