// 银杏叶的形状。叶柄在 (0, 0)，叶子朝上长，r 是叶面半径。画布上的、字里的小标记都用这一份，写成 SVG 的 d。

const n = (value: number) => Math.round(value * 100) / 100;

/** 叶面的外轮廓：两边是凹进去的弧，上边有波，正中一道缺口 */
export function leafPath(r: number): string {
  const at = (x: number, y: number) => `${n(x * r)} ${n(y * r)}`;
  return [
    'M0 0',
    `C${at(-0.09, -0.3)} ${at(-0.44, -0.5)} ${at(-0.93, -0.55)}`,
    `C${at(-0.96, -0.68)} ${at(-0.84, -0.82)} ${at(-0.7, -0.86)}`,
    `C${at(-0.56, -1.03)} ${at(-0.24, -1.08)} ${at(-0.09, -1)}`,
    `Q${at(-0.02, -0.857)} ${at(0, -0.74)}`,
    `Q${at(0.02, -0.857)} ${at(0.09, -1)}`,
    `C${at(0.24, -1.08)} ${at(0.56, -1.03)} ${at(0.7, -0.86)}`,
    `C${at(0.84, -0.82)} ${at(0.96, -0.68)} ${at(0.93, -0.55)}`,
    `C${at(0.44, -0.5)} ${at(0.09, -0.3)} 0 0Z`,
  ].join('');
}

/** 叶脉：从叶柄往上散开 count 根，越往外越弯；正中那根对着缺口，短一截 */
export function veinPath(r: number, count: number): string {
  let d = '';
  for (let i = 0; i < count; i++) {
    const side = count === 1 ? 0 : (i / (count - 1)) * 2 - 1;
    const length = r * (0.9 - 0.1 * Math.abs(side) - (Math.abs(side) < 0.08 ? 0.16 : 0));
    const x = Math.sin(side * 1.02) * length;
    const y = -Math.cos(side * 1.02) * length;
    d += `M0 0Q${n(x * 0.26)} ${n(y * 0.62)} ${n(x)} ${n(y)}`;
  }
  return d;
}
