// 改知识库、改提示词的一处，写成一句话（纯函数）：在哪一页，改了哪一句、改成什么；站在那一页上看它的小卡（EditedCard）写什么。
import type { EditKnown, EditRow, EditPrompt } from '../../bridge';
import { MARK_WORDS } from '../../topic-page';

/** 每日检查列的，还没改：等用户点，或者用户点了不改 */
export const isWaiting = ({ state }: Pick<EditRow, 'state'>) => state === 'asked' || state === 'declined';

/** 标记的中文名；认不出的不写 */
export const markName = (mark: string | null) => (mark && mark in MARK_WORDS ? MARK_WORDS[mark as keyof typeof MARK_WORDS] : '');

/** titled：上面的题目里已经写着是哪一页，这里不再写 */
export function knownText({ kind, on, text, was }: EditRow, { name, claim, said, section }: EditKnown, titled = false): string {
  if (titled) {
    const line = `「${said ?? ''}」`, words = text ? `「${was}」改为「${text}」` : `去掉了「${was}」`;
    if (kind === 'worded') return section ? `「${section}」里，${words}` : words;
    if (kind === 'marked') return `${line}标为${markName(text)}`;
    if (kind === 'removed' && said) return `拿掉了${line}`;
    if (kind === 'noted') return text ? `简介改为「${text}」` : '去掉了简介';
    if (kind === 'starred') return on ? '已标星' : '已取消标星';
    if (kind === 'moved' && !claim && !said) return `挪到了「${text}」`;
  }
  const page = `「${name}」`, line = `「${said ?? ''}」`;
  if (kind === 'worded' && section) return `${page}的「${section}」里，${text ? `「${was}」改为「${text}」` : `去掉了「${was}」`}`;
  if (kind === 'worded') return `${page}里的一句改为「${text}」`;
  if (kind === 'marked') return `${page}里的${line}标为${markName(text)}`;
  if (kind === 'moved') return `${claim || said ? line : page}挪到了「${text}」`;
  if (kind === 'removed') return said ? `从${page}拿掉了${line}` : `删除了主题${page}`;
  if (kind === 'renamed') return `「${was}」改名为「${text}」`;
  if (kind === 'noted') return text ? `${page}的简介改为「${text}」` : `去掉了${page}的简介`;
  if (kind === 'merged') return `${page}并进了「${text}」`;
  if (kind === 'starred') return on ? `${page}已标星` : `${page}已取消标星`;
  return kind === 'made' ? `新建了主题${page}` : '';
}

export function promptText({ kind, on, text, was }: EditRow, { title }: EditPrompt): string {
  const name = `提示词「${title}」`;
  if (kind === 'renamed') return `提示词「${was}」改名为「${text}」`;
  if (kind === 'moved') return `${name}挪到了「${text}」`;
  if (kind === 'starred') return on ? `${name}已标星` : `${name}已取消标星`;
  return kind === 'trashed' ? `${name}${on ? '已移到废纸篓' : '已放回'}` : '';
}

/** 小卡的题目：为什么改的；没说为什么的写照什么改的、动了什么 */
export function cardTitle({ kind, state, why, quote, known }: EditRow): string {
  if (isWaiting({ state })) return why?.replace(/。$/, '') ?? (kind === 'removed' ? '原文没有提到' : '和原文不一致');
  if (state === 'undone') return kind === 'worded' ? '已撤销，恢复为原来的写法' : '已撤销';
  if (why) return why.replace(/。$/, '');
  if (kind === 'worded') return quote ? '已按原文修改' : '已按你的说法修改';
  if (kind === 'marked') return '已更换标记';
  if (kind === 'noted') return '已修改简介';
  if (kind === 'moved') return known?.claim ? '已移到这个主题' : '已移动';
  if (kind === 'removed') return '已拿掉一句';
  return kind === 'renamed' ? '已改名' : kind === 'merged' ? '已并入这个主题' : '新建的主题';
}

/** 题目下面一行：原来是什么样。改了字的另画（旧的划掉、新的挨着写） */
export function cardText({ kind, was, text, known }: EditRow): string {
  if (kind === 'marked') return `标记由「${markName(was)}」改为「${markName(text)}」`;
  if (kind === 'renamed') return `原名「${was}」`;
  if (kind === 'noted') return was ? `原来的简介：${was}` : '原来没有简介';
  if (kind === 'moved') return was ? `原来在「${was}」` : '';
  if (kind === 'removed') return known?.said ?? '';
  return kind === 'merged' ? `并入的是「${known?.name ?? ''}」` : '';
}
