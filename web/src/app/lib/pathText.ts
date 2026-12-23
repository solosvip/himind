// 复制路径给 AI 时剪贴板里放什么（第 1 段第 17 张工单，规格用户故事 51、52）：
// 一条只放 内容.md 的完整路径（像以前在访达里右键复制路径，粘到哪儿都能用）；
// 几条每条一行「- 名字（@账号）「正文开头」：路径」，AI 看得出哪条是哪条，顺着路径去读。按列表里的先后，没有文件的不写。
import type { ContentPath, Item } from '../../bridge';

/** 一行里正文开头最多几个字 */
const LEAD = 30;

export interface PathText {
  /** 放进剪贴板的字；一条文件都没有是空的 */
  text: string;
  /** 复制了几条 */
  copied: number;
  /** 几条没有文件（只存了链接、还没补全，或者文件被挪走了） */
  missing: number;
}

export function pathText(items: readonly Item[], paths: readonly ContentPath[]): PathText {
  const where = new Map(paths.map((one) => [one.id, one.path]));
  const found = items.flatMap((item) => {
    const path = where.get(item.id);
    return path ? [{ item, path }] : [];
  });
  const missing = items.length - found.length;
  if (items.length === 1) return { text: found[0]?.path ?? '', copied: found.length, missing };
  const text = found.map(({ item, path }) => `- ${titleOf(item)}：${path}`).join('\n');
  return { text, copied: found.length, missing };
}

/** 名字（@账号）「正文开头…」；还不知道是谁的只写正文开头 */
export function titleOf(item: Item): string {
  const words = item.lead.replace(/\s+/g, ' ').trim();
  const lead = words.length > LEAD ? `${words.slice(0, LEAD)}…` : words; // 省略号例外：截断的长文
  const who = item.authorHandle ? `${item.authorName || item.authorHandle}（@${item.authorHandle}）` : '';
  return lead ? `${who}「${lead}」` : who || '一条收藏';
}
