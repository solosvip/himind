// 列表工具栏的标题（DESIGN.md「布局」：只有一行）：这个来源的全部叫「全部推文」，废纸篓、归档就叫「废纸篓」「归档」，尚未归类就叫「尚未归类」，一个分类就是分类的名字
// （删掉了的分类叫「分类」，第 13 张工单）；作者目录叫「全部作者」，一个作者的作者页是他的名字（还不知道是谁时叫「作者」，第 14 张）；
// 搜索结果页把条件都写出来：搜索「词」 · 分类 · 作者 · 本周收藏的（第 18 张，「‹ 返回 …」也照它写）；全部来源一起搜的最后写「全部来源」（侧栏哪个来源都不亮，搜索第 08 张）。
// 助手写的一份报告是它的题目，列在一起的那一页叫「写过的报告」，改过的一批是那一批的名字，列在一起的那一页叫「改动」；知识库的几页写分类、条目类型的名字；在知识库里找到的那一页和搜索结果页一个写法。
import {
  ARCHIVE, authorOf, categoryOf, CHECK, editOf, INBOX, inArchive, inAssistant, inBin, inCheck, inDirectory, inEdits, inInbox, inKb, inPrompts,
  inTrash, inUnsorted, ORIGINAL, PROMPTS, reportOf, searchText, UNSORTED, type Page,
} from '../../nav';
import { NO_QUERY, readQuery, searchTitle } from '../../search';
import { ALL_SOURCES, allTitle, directoryTitle, sourceById } from '../../sources';

export interface TitleNames {
  category(id: number): string | undefined;
  author(id: string): string | undefined;
  /** 知识库里的主干、分支、主题叫什么 */
  kb?(id: string): string | undefined;
  /** 一份报告的题目、改过的一批叫什么 */
  report?(id: number): string | undefined;
  edit?(id: number): string | undefined;
}

const NO_NAMES: TitleNames = { category: () => undefined, author: () => undefined };

export function pageTitle(page: Page, names: TitleNames = NO_NAMES): string {
  // 知识库：整棵树叫「知识树」，走进去的几层、一个方向的列表、一个条目写它自己的名字（path 是「哪一种、号」）
  const [kind, part] = page.path;
  if (inKb(page) && kind === 'waiting') return '待归类';
  if (inKb(page) && kind === 'recent') return '最近更新';
  if (inKb(page) && kind === 'find') return searchTitle({ ...NO_QUERY, q: part ?? '' }, names);
  const unnamed = kind === 'list' || kind === 'entry' ? '知识库' : kind === ORIGINAL ? '原文' : '知识树';
  if (inKb(page)) return (part !== undefined && names.kb?.(part)) || unnamed;
  if (inPrompts(page)) return PROMPTS;
  const report = reportOf(page), edit = editOf(page);
  if (inCheck(page)) return CHECK;
  if (inBin(page)) return '废纸篓';
  if (edit !== null || inEdits(page)) return (edit !== null && names.edit?.(edit)) || '改动';
  if (inAssistant(page)) return report === null ? '写过的报告' : (names.report?.(report) ?? '报告');
  if (inInbox(page)) return INBOX;
  if (inTrash(page)) return '废纸篓';
  if (inArchive(page)) return ARCHIVE;
  if (inUnsorted(page)) return UNSORTED;
  const search = searchText(page);
  if (search !== null) return page.source === ALL_SOURCES.id ? `${searchTitle(readQuery(search), names)} · ${ALL_SOURCES.name}` : searchTitle(readQuery(search), names);
  const category = categoryOf(page);
  if (category !== null) return names.category(category) ?? '分类';
  const source = sourceById(page.source);
  const author = authorOf(page);
  if (author !== null) return names.author(author) ?? '作者';
  if (inDirectory(page)) return (source && directoryTitle(source)) ?? '作者';
  return source ? allTitle(source) : '';
}
