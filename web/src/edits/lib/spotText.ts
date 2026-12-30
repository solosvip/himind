// 改知识库、改提示词的一处，写成一句话（纯函数）：在哪一页，改了哪一句、改成什么。
import type { EditKnown, EditRow, EditPrompt } from '../../bridge';
import { MARK_WORDS } from '../../topic-page';

/** 标记的中文名；认不出的不写 */
export const markName = (mark: string | null) => (mark && mark in MARK_WORDS ? MARK_WORDS[mark as keyof typeof MARK_WORDS] : '');

export function knownText({ kind, on, text, was }: EditRow, { name, claim, said, section }: EditKnown): string {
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
