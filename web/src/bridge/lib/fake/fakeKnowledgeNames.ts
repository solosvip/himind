// 编的知识库里哪几处的号是定死的：和样例（app/Tests/Samples/knowledge）里同名的用同一个号。
// 树、条目、待归类、最近更新、找到的都从这里取：同一个号到处是同一个名字，从哪一页点过去都是它（fakeKnowledge.test.ts 守着）。
const FIXED: Record<string, number> = {
  咖啡: 1, 冲煮: 11, 豆子: 12, 光照: 21, 浇水: 22, 保养: 31, 手冲: 111, 意式: 112,
  手冲发酸怎么调: 301, 水温多少合适: 302, 闷蒸要不要做: 303, 浓缩流得太快怎么办: 304, 豆子放多久还能喝: 305, 朝北的阳台能种什么: 306,
  '叶子发黄，是水多还是水少': 307, 链条多久上一次油: 308,
  // 这两个样例里没有，接着往后排
  多久浇一次水: 309, 粉水比从几开始: 310,
  // 没上树的几页（fakeLoose.ts），和归在「手冲发酸怎么调」下面的两页
  浅烘怎么冲: 312, 小林: 313, 老周: 314, 旧书摊: 315, 咖啡豆的保质期: 316, 手冲发酸怎么调的几个例子: 317, 陈姨: 318, 小林的咖啡车: 319,
};
/** 最近更新里动到的三个主题 */
export const LATELY: readonly string[] = ['手冲发酸怎么调', '多久浇一次水', '水温多少合适'];
/** 树上别的几处从这后面数起，躲开样例里的号；它除以 3、4、5、7 都没有余数，照号编出来的标星、几句说法不受影响 */
const AFTER = 4200;

const idOf = (n: number) => `n${String(n).padStart(10, '0')}`;

/** 树上第 made 个（从 1 数起）、叫这个名字的，用哪个号 */
export const placeId = (name: string, made: number) => idOf(FIXED[name] ?? AFTER + made);

/** 定死了号的一个主题 */
export function topicNamed(name: string): { id: string; name: string } {
  const n = FIXED[name];
  if (n === undefined) throw new Error(`「${name}」没有定死的号，先写进 fakeKnowledgeNames.ts`);
  return { id: idOf(n), name };
}
