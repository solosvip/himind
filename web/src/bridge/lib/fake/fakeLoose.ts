// 假外框里没上树的几页（页面地址写 ?kbloose=1 才有）：待归类里等着放的两摞、可能是同一样的一对，点开的那几页。字全是编的日常小事。
// 放好、合上、说不是以后从名单里拿掉；撤回由 fakeRecords.ts 照记下的换回去。
import { topicNamed } from './fakeKnowledgeNames';

const asked = () => new URLSearchParams(globalThis.location?.search ?? '').has('kbloose');

interface Page {
  id: string;
  name: string;
  line: string;
  items: number;
  below: number;
  path?: string[];
}
interface Stack {
  id: string;
  name?: string;
  why: string;
  near?: { id: string; name: string; path: string[] };
  pages: Page[];
}
interface Twin {
  pages: Page[];
  why: string;
}
export interface Loose {
  stacks: Stack[];
  twins: Twin[];
}

const page = (name: string, line: string, items: number, below = 0): Page => ({ ...topicNamed(name), line, items, below });

const LIN = page('小林', '写咖啡的人，每天记一杯，周末在河边出摊', 3, 1);
const PAGES = [LIN, page('老周', '街口修自行车的，链条和变速都找他', 2), page('陈姨', '楼下花店的老板，教过怎么给月季剪枝', 1)];
const STALL = page('旧书摊', '周末在河边摆摊的几家', 2);
const KEEPS = page('咖啡豆的保质期', '买回来的豆子能放几天', 1);
/** 归在小林下面的那一页 */
const CART = page('小林的咖啡车', '一辆改过的三轮车，能连着出二十杯', 2);

/** 一开始有的；没写 ?kbloose 是空的 */
export const looseNow = (): Loose => !asked() ? { stacks: [], twins: [] } : {
  stacks: [
    { id: LIN.id, name: '人', why: '现有的主干、分支里没有「人」', near: { ...topicNamed('咖啡'), path: [] }, pages: PAGES },
    { id: STALL.id, why: '还没有合适的主干或分支', pages: [STALL] },
  ],
  twins: [{ pages: [KEEPS, { ...page('豆子放多久还能喝', '开封两周以后香味掉得很快', 2), path: ['咖啡', '豆子'] }], why: '讲的都是豆子能放多久' }],
};

/** 点开没上树的一页：归在谁下面，下面又有谁 */
export function loosePage(id: string) {
  const held = asked() ? [...PAGES, STALL, KEEPS, CART].find((one) => one.id === id) : undefined;
  return held && { ...held, above: held === CART ? [LIN] : [], under: held === LIN ? [CART] : [] };
}

/** 改完剩下的；不是这几页的改动回 null */
export function changeLoose(now: Loose, sent: { op?: string; kind?: string; name?: string; ids?: readonly string[] }): { left: Loose; text: string } | null {
  const ids = new Set(sent.ids);
  const holds = (pages: readonly Page[]) => pages.some((one) => ids.has(one.id));
  if (sent.op === 'create' && sent.kind === 'trunk') {
    return { left: { ...now, stacks: now.stacks.filter((one) => one.name !== sent.name) }, text: `新增主干「${sent.name}」` };
  }
  if (sent.op === 'move' && now.stacks.some((one) => holds(one.pages))) {
    const stacks = now.stacks.map((one) => ({ ...one, pages: one.pages.filter((its) => !ids.has(its.id)) })).filter((one) => one.pages.length);
    return { left: { ...now, stacks: stacks.map((one) => ({ ...one, id: one.pages[0]!.id })) }, text: '移到别处' };
  }
  if ((sent.op === 'merge' || sent.op === 'apart') && now.twins.some((one) => holds(one.pages))) {
    return { left: { ...now, twins: now.twins.filter((one) => !holds(one.pages)) }, text: sent.op === 'merge' ? '合并两页' : '说明不是同一样' };
  }
  return null;
}
