// 分类名字的几条规矩（和后台 ItemCategories 一样）：去掉头尾空白；同一层里不能重，不同的上一层下面可以同名（待定第 150 张）；
// 拖到「拖到这里新建分类」上时先起名「新分类」，有了就「新分类 2」「新分类 3」……（新原型 拖放.js），起完马上让人改。

export const cleanName = (text: string) => text.trim();

/** 没人用的名字：base，有了就 base 2、base 3……（taken 给同一层的名字） */
export function freshName(taken: readonly string[], base = '新分类'): string {
  const used = new Set(taken);
  if (!used.has(base)) return base;
  for (let n = 2; ; n++) if (!used.has(`${base} ${n}`)) return `${base} ${n}`;
}
