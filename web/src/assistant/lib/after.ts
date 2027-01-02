// 一句答完了，窗口怎么动（纯函数）。指着一条、用户没走开：打开那一条，框收着写答的话；话长的框也展开。只有话、指着几条：框自己展开。
// 用户已经换了页、换了条，或者正在框里打着字：不换页也不展开，框收着的写上答了什么，他自己来看。
// 照标注改的：人就在那一批上，改好的几处自己亮，不换到别处去；有没改成的才展开，看它怎么说。改了别的东西的：改在他正看着的那一页上，也收着，那一行后面跟着「撤销」；改了好几条收藏、分类的，换到那一批，一处处看得到；
// 正在每日检查那张单子、一批改动上一处处看的，只改了一条就留在那儿，不把他带走；
// 只改了知识库里一处的，去那一页那一句，旧的划掉、新的写在后面。
// 存到知识库聊着整理的：它说看法、问他的时候展开给他看；说定了、写好了一页的，收起框、打开那一页。
// 替他点的（DeedRows）：等他点「执行」的、没做成的展开给他看；都做好了框收着，后面跟着「撤销」；带他去了哪一页的，人已经在那儿，也收着。
import type { AssistantLine, AssistantRef } from '../../bridge';
import { batchRef, plainAnswer, readAnswer, type Cited } from './answer';

/** 收着的框一行写不下、又不只是「就是这条」的 */
const LONG = 60;

export interface After {
  open: Cited | null;
  show: boolean;
  /** 展开着的收起来：要看的是刚写好的那一页 */
  fold?: true;
}

export interface AfterInput {
  /** 说的时候和现在不在一个地方 */
  moved: boolean;
  /** 正在框里打字 */
  typing: boolean;
  /** 正开着每日检查的单子、一批改动 */
  onBatch?: boolean;
  /** 正开着的就是它 */
  here(ref: AssistantRef): boolean;
}

/** 这一句写好了知识库的一页（新写的、改好的都算），撤得回去 */
export const wrotePage = ({ undo, refs, edit, deeds }: Pick<AssistantLine, 'undo' | 'refs' | 'edit' | 'deeds'>): boolean =>
  undo !== null && !edit && !deeds?.length && refs.some((one) => one.kind === 'topic');

export function afterwards(line: AssistantLine, { moved, typing, onBatch, here }: AfterInput): After {
  if (moved || typing || line.state === 'stopped') return { open: null, show: false };
  if (line.form) return { open: null, show: true };
  if (line.replies) return { open: null, show: true };
  if (line.state === 'done' && wrotePage(line)) {
    const [made] = readAnswer(line).cited;
    return { open: made && !here(made.ref) ? made : null, show: false, fold: true };
  }
  if (line.notes) return { open: null, show: (line.edit?.done ?? 0) < line.notes.length };
  const deeds = line.state === 'done' ? (line.deeds ?? []) : [];
  if (deeds.length && !line.edit) {
    const waits = deeds.some(({ state }) => state === 'waiting' || state === 'failed'), went = deeds.some((one) => one.going);
    return { open: null, show: waits || (!went && plainAnswer(line).length > LONG) };
  }
  const batch = line.state === 'done' && line.edit && (line.edit.at || line.edit.done + line.edit.unsure > 1) ? batchRef(line.edit) : null;
  if (batch) return { open: here(batch) ? null : { ref: batch, quote: undefined }, show: false };
  const stays = onBatch && line.edit, { cited } = readAnswer(line);
  const only = !stays && line.state === 'done' && cited.length === 1 && !here(cited[0]!.ref) ? cited[0]! : null;
  return { open: only, show: line.undo === null && (only === null || plainAnswer(line).length > LONG) };
}
