/** 小面板里打字筛：空着的全留；名字里有这几个字（不分大小写）就留 */
export function nameMatches(name: string, query: string): boolean {
  const q = query.trim().toLowerCase();
  return !q || name.toLowerCase().includes(q);
}
