// ⌘K 里列出来的（第 1 段第 19 张工单，照新原型 命令面板.js 的 results）：一个框找到作者、分类、内容，也能直接做事。
// - 没打字：对开着的这条（选着几条时是那几条）能做的事，组名写一次它的开头、每行只写做什么；下面是「操作」。
// - 打了字：先看名字、拼音首字母对不对得上——「前往」（来源、设置、废纸篓）、作者、分类；对开着的这条能做的、「操作」里对得上的也留着；
//   名字或拼音开头就对上的地方排到最前面（打「设置」回车是去设置）。后台搜到的内容排在后面，最后一行总是「在全部内容中搜索」。
// 只算列哪些、各做什么（act），不碰页面：做由 CommandPalette 交给 App。
// 知识库露出来时（第 34 张）：对开着的这条多一行「进知识库」（进过的是「查看知识库条目」），「前往」里多一个「知识库」。
import type { Author, Category, Item } from '../../bridge';
import { categoryIcon, categoryPath } from '../../categories';
import { authorPage, categoryPage, kbPage, TRASH, unsortedPage, type Page } from '../../nav';
import { agoText, pangu } from '../../shared';
import { keyText } from '../../shortcuts';
import { sourceById } from '../../sources';
import type { IconName } from '../../icons';

/** 对开着的这条（几条）做的事：和列表上按的键是同一件事 */
export type ItemAct = 'star' | 'read' | 'file' | 'copy' | 'original' | 'kb';

export type Act =
  | { kind: 'item'; act: ItemAct }
  | { kind: 'sidebar' }
  | { kind: 'newCategory' }
  | { kind: 'go'; page: Page }
  | { kind: 'settings' }
  | { kind: 'open'; id: number; source: string }
  | { kind: 'search'; q: string };

export interface Row {
  /** 一组里不重的名字（React 的 key、检查里认） */
  key: string;
  icon?: IconName;
  /** 作者、内容：左边是头像 */
  avatar?: { src: string | null; name: string };
  title: string;
  /** 名字下面一行灰字（「X · 3 条 · @amu_tools」） */
  sub?: string;
  /** 右边的键帽（这件事平时按什么） */
  shortcut?: string;
  act: Act;
}

export interface Group {
  /** 组名；最后那一行（在全部内容里搜）没有 */
  title: string;
  rows: Row[];
}

export interface PaletteData {
  /** 开着的那条、选着的那几条；没有是 null */
  /** original：「O」那一行写什么、用哪个图标（推文是原帖、文章是原文，本机的文件是用默认程序打开） */
  /** kb：进知识库那一行（add 进知识库、view 查看已经进了的条目）；知识库藏着时不写 */
  target: { title: string; count: number; starred: boolean; read: boolean; original?: { label: string; icon: 'external' | 'folder' }; kb?: 'add' | 'view' } | null;
  /** 知识库露出来了（「前往」里有它） */
  kb?: boolean;
  /** 侧栏现在显示着 */
  sidebarShown: boolean;
  /** 收过东西的来源，照侧栏的顺序 */
  sources: readonly string[];
  /** 现在在哪个来源：「废纸篓」、分类去它的 */
  source: string;
  authors: readonly { source: string; author: Author }[];
  categories: readonly { category: Category; count: number }[];
  /** 后台搜到的内容（最新的几条）；还没问回来是 null */
  found: readonly Item[] | null;
  now: Date;
}

/** 每组最多几行 */
export const MAX_ACTS = 4;
export const MAX_AUTHORS = 6;
export const MAX_FOUND = 6;
/** 内容一行最多写几个字 */
const TITLE_CHARS = 48;

const oneLine = (text: string) => text.replace(/\s*\n+\s*/g, ' ').trim();
const nameOf = (source: string) => sourceById(source)?.name ?? source;

export function results(input: string, data: PaletteData): Group[] {
  const k = input.trim().toLowerCase();
  const hit = (...texts: string[]) => !k || texts.some((text) => text.toLowerCase().includes(k));
  const groups: Group[] = [];

  const target = data.target;
  if (target) {
    const many = target.count > 1;
    const rows: Row[] = [
      { key: 'star', icon: target.starred ? 'starFill' : 'star', title: target.starred ? '取消标星' : '标星', shortcut: keyText('star'), act: { kind: 'item', act: 'star' }, keys: 'bx biaoxing qxbx star' },
      { key: 'read', icon: 'unread', title: target.read ? '标为未读' : '标为已读', shortcut: keyText('read'), act: { kind: 'item', act: 'read' }, keys: 'bwwd bwyd weidu yidu read' },
      { key: 'file', icon: 'tag', title: '放进分类', shortcut: keyText('file'), act: { kind: 'item', act: 'file' }, keys: 'fjfl fl fenlei' },
      ...(target.kb === 'view'
        ? [{ key: 'kb', icon: 'bookFill', title: '查看知识库条目', act: { kind: 'item', act: 'kb' }, keys: 'ckzsk zsk zhishiku kb tiaomu' } as const]
        : target.kb === 'add'
          ? [{ key: 'kb', icon: 'book', title: '进知识库', shortcut: keyText('kb'), act: { kind: 'item', act: 'kb' }, keys: 'jzsk zsk zhishiku kb ruku' } as const]
          : []),
      { key: 'copy', icon: 'copy', title: many ? `复制 ${target.count} 条的路径给 AI` : '复制路径给 AI', shortcut: keyText('copy'), act: { kind: 'item', act: 'copy' }, keys: 'fzlj fz fuzhi lujing ai' },
      ...(many ? [] : [{ key: 'original', icon: target.original?.icon ?? 'external', title: target.original?.label ?? '在浏览器打开原帖', shortcut: keyText('original'), act: { kind: 'item', act: 'original' }, keys: 'dkyt yt yuantie dkyw yuanwen dakai llq open zfd fangda finder' } as const]),
    ]
      .filter(({ title, keys }) => hit(title, keys))
      .map(({ keys: _keys, ...row }) => row as Row);
    if (rows.length) groups.push({ title: many ? `已选 ${target.count} 条` : oneLine(target.title), rows });
  }

  const acts = [
    { key: 'sidebar', icon: 'sidebar', title: data.sidebarShown ? '隐藏侧栏' : '显示侧栏', shortcut: keyText('toggleSidebar'), act: { kind: 'sidebar' }, keys: 'xscl yccl cebian sidebar' },
    { key: 'newCategory', icon: 'plus', title: '新建分类', act: { kind: 'newCategory' }, keys: 'xjfl xinjian fenlei' },
  ] as const;
  const shown = acts.filter(({ title, keys }) => hit(title, keys)).map(({ keys: _keys, ...row }): Row => ({ ...row }));
  if (shown.length) groups.push({ title: '操作', rows: shown.slice(0, MAX_ACTS) });
  if (!k) return groups;

  // 前往：名字或拼音开头就对上的，这一组排到最前面——打「设置」回车是去设置，不是对开着的这条做什么
  type Place = Row & { keys: string };
  const settings: Place = { key: 'settings', icon: 'gear', title: '设置', keys: 'sz shezhi settings', act: { kind: 'settings' } };
  const trash: Place = { key: 'trash', icon: 'trash', title: pangu(`${nameOf(data.source)}的废纸篓`), keys: 'fzl feizhilou trash', act: { kind: 'go', page: { source: data.source, path: [TRASH] } } };
  // 尚未归类（待定第 31 张）：现在这个来源里还没放进分类的
  const unsorted: Place = { key: 'unsorted', icon: 'inbox', title: pangu(`${nameOf(data.source)}的尚未归类`), keys: 'swgl shangweiguilei unsorted', act: { kind: 'go', page: unsortedPage(data.source) } };
  const places = [
    ...data.sources.map((id): Place => {
      const source = sourceById(id);
      return { key: `source-${id}`, icon: source?.icon ?? 'stack', title: nameOf(id), keys: source?.keys ?? '', act: { kind: 'go', page: { source: id, path: [] } } };
    }),
    ...(data.kb ? [{ key: 'kb', icon: 'library', title: '知识库', keys: 'zsk zhishiku kb knowledge', act: { kind: 'go', page: kbPage() } } satisfies Place] : []),
    settings,
    unsorted,
    trash,
  ].filter(({ title, keys }) => hit(title, keys));
  if (places.length) {
    const group: Group = { title: '前往', rows: places.map(({ keys: _keys, ...row }) => row) };
    const leads = places.some(({ title, keys }) => [title, ...keys.split(' ')].some((word) => word.toLowerCase().startsWith(k)));
    if (leads) groups.unshift(group);
    else groups.push(group);
  }

  const authors = data.authors
    .filter(({ author }) => author.name.toLowerCase().includes(k) || author.handle.toLowerCase().includes(k) || author.initials.includes(k))
    .sort((a, b) => b.author.count - a.author.count);
  if (authors.length)
    groups.push({
      title: `作者 · ${authors.length}`,
      rows: authors.slice(0, MAX_AUTHORS).map(({ source, author }) => ({
        key: `author-${source}-${author.id}`,
        avatar: { src: author.avatar, name: author.name },
        title: author.name,
        sub: `${nameOf(source)} · ${author.count} 条${author.handle ? ` · @${author.handle}` : ''}`,
        act: { kind: 'go', page: authorPage(source, author.id) },
      })),
    });

  const all = data.categories.map((one) => one.category);
  const categories = data.categories.filter(({ category }) => hit(category.name) || category.initials.includes(k));
  if (categories.length)
    groups.push({
      title: '分类',
      rows: categories.map(({ category, count }) => ({
        key: `category-${category.id}`,
        icon: categoryIcon(category),
        title: categoryPath(category, all),
        sub: `分类 · ${count} 条${sourceById(data.source)?.word ?? ''}`,
        act: { kind: 'go', page: categoryPage(data.source, category.id) },
      })),
    });

  const found = (data.found ?? []).slice(0, MAX_FOUND);
  if (found.length)
    groups.push({
      title: '内容',
      rows: found.map((item) => ({
        key: `item-${item.id}`,
        avatar: { src: item.avatar, name: item.authorName ?? item.authorHandle },
        title: oneLine(item.lead).slice(0, TITLE_CHARS),
        sub: `${nameOf(item.source)} · ${item.authorName ?? item.authorHandle} · ${agoText(item.savedAt, data.now)}`,
        act: { kind: 'open', id: item.id, source: item.source },
      })),
    });

  groups.push({ title: '', rows: [{ key: 'search', icon: 'search', title: `在全部内容中搜索「${input.trim()}」`, sub: '列出全部结果', act: { kind: 'search', q: input.trim() } }] });
  return groups;
}
