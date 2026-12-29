// 选题写没写过：三种叫什么，改完那句话怎么说，一种都没有时怎么说。
import type { Idea, IdeaState } from '../../bridge';

export const IDEA_STATES: readonly { value: IdeaState; label: string }[] = [
  { value: 'unwritten', label: '未写' },
  { value: 'written', label: '已写' },
  { value: 'passed', label: '已过时' },
];

export const ideaLabel = (state: IdeaState): string => IDEA_STATES.find((one) => one.value === state)!.label;

/** 列表里这一种一条都没有时写的 */
export const NO_IDEAS: Record<IdeaState, { title: string; note: string }> = {
  unwritten: { title: '没有未写的选题', note: '标为已写、已过时的，可在右上角切换查看。' },
  written: { title: '没有已写的选题', note: '写完一个选题后，将它的状态改为「已写」，就会列在这里。' },
  passed: { title: '没有已过时的选题', note: '不再需要写的选题，将它的状态改为「已过时」，就会列在这里。' },
};

/** 这一下改的只是链接：原来就是已写，还是已写 */
export const onlyLink = (was: Idea, state: IdeaState): boolean => was.state === state;

/** 改成了说的一句 */
export function doneText(was: Idea, state: IdeaState, url: string): string {
  if (onlyLink(was, state)) return url ? '已保存发布链接' : '已移除发布链接';
  return state === 'unwritten' ? '已改回「未写」' : `已标为「${ideaLabel(state)}」`;
}

/** 没改成说的一句 */
export function failText(was: Idea, state: IdeaState, why: string): string {
  return `${onlyLink(was, state) ? '无法保存发布链接' : `无法标为「${ideaLabel(state)}」`}：${why}`;
}
