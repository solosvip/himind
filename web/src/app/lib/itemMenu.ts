// 一条的菜单（照新原型 行为.js 的 itemsFor）：行上的「更多」、详情工具栏上的「更多」、右键都是这一份。
// 有：打开、在浏览器打开原帖（文章是原文；本机的文件是用默认程序打开，下面另有在访达中显示）、打开作者页（第 14 张；还不知道是谁的没有这一项），标为已读 / 未读、标星 / 取消标星（第 12 张工单），放进分类（T，第 13 张），
// 复制路径给 AI（⌘C，第 17 张；几条时写「复制 N 条的路径给 AI」），下载全部图片和视频 / 删除全部已下载的图片和视频、导出 ▸ 图片和视频 / MD 文档 / HTML 网页
// （下载与导出第 03 张，media-files 写；几条一起也行），
// 转文字（视频转文字第 04 张：选着的里有带视频的推文才有，几条一起排上），现在处理（搜索第 06 张：打开了语义搜索才有，插到本地处理队列最前面），
// 编辑介绍、生成中文介绍（GitHub这条线第 13、08 张：一个 GitHub 项目才有，已经有的重新写、先看再换），重做封面（第 18 张：几个项目一起也行），隔一条线，归档（GitHub 项目才有），移到废纸篓（⌘⌫，第 15 张；废纸篓里的换成「从废纸篓放回」「彻底删除」，归档的是「恢复」「彻底删除」）。
// 不给其他 AI 看 / 允许其他 AI 看（知识库第 07 张）：设置里允许其他 AI 查阅以前也能先标好；废纸篓里的本来就不给，没有这一项。
// 存到知识库（L）：几条一起也行，废纸篓里的没有。
// 整理提示词（提示词第 01 张）：几条一起也行，GitHub 的项目、废纸篓里的没有；这一版还没放出来时整项没有。
import type { Item, ItemExportFormat, MediaFiles } from '../../bridge';
import { exportTiers, itemFileEntries, type Originals } from '../../media-files';
import type { MenuEntry } from '../../parts';
import { canGather } from '../../prompts';
import { keyText } from '../../shortcuts';
import { originalLabel, sourceById } from '../../sources';

export interface ItemMenuRun {
  open(item: Item): void;
  original(item: Item): void;
  /** 在访达中显示（本机文件的那一项） */
  reveal(item: Item): void;
  /** 去这一条作者的作者页 */
  author(item: Item): void;
  toggleRead(items: readonly Item[]): void;
  toggleStar(items: readonly Item[]): void;
  /** 不给其他 AI 看，都标过了的是允许 */
  toggleWithheld(items: readonly Item[]): void;
  /** 开选分类的小面板 */
  file(items: readonly Item[]): void;
  /** 复制 内容.md 的路径给 AI */
  copy(items: readonly Item[]): void;
  /** 移到废纸篓；back 是放回 */
  trash(items: readonly Item[], back: boolean): void;
  /** 归档（GitHub 项目） */
  archive(items: readonly Item[]): void;
  /** 彻底删除（先确认） */
  purge(items: readonly Item[]): void;
  /** 存到知识库 */
  kb(items: readonly Item[]): void;
  /** 这几条的图片和视频现在怎样（打开菜单前问的后台；菜单写「下载」还是「删除已下载的」照它） */
  files: MediaFiles;
  /** 下载到资料库、删除已下载的（下载与导出第 03 张） */
  download(items: readonly Item[]): void;
  removeFiles(items: readonly Item[]): void;
  /** 导出：先选导出到哪 */
  export(items: readonly Item[], format: ItemExportFormat, lines?: number): void;
  /** 把这几条里的视频排上转文字 */
  transcribe(items: readonly Item[]): void;
  /** 重做这几个 GitHub 项目的封面（先写清约多少元、再确认） */
  redraw(items: readonly Item[]): void;
  /** 给这个 GitHub 项目写中文介绍，有了的重新写 */
  intro(item: Item): void;
  /** 打开这个项目、摊开改介绍的表单 */
  editIntro(item: Item): void;
  /** 把这几条里的提示词整理出来；还没放出来时不给 */
  prompts?(items: readonly Item[]): void;
  /** 这几条现在就算语义搜索要的（插到本地处理队列最前面）；没打开语义搜索时不给 */
  process?(items: readonly Item[]): void;
}

/** 能转文字的来源（抖音这条线第 07 张起抖音、小红书第 08 张起视频笔记、Reddit这条线第 04 张起视频帖、哔哩哔哩这条线第 08 张起哔哩哔哩的视频也能转；公众号文章里的视频列表那一行看不出来，在详情里转） */
const TRANSCRIBED: readonly string[] = ['x', 'douyin', 'xhs', 'reddit', 'bili', 'ins'];
/** 列表里看得出带视频的推文、抖音、小红书视频笔记、Reddit 视频帖、哔哩哔哩视频（第一条的媒体；评论里的视频后台一起转，菜单照第一条判）；
 *  电脑上拖进来的视频本身就是（「视频」这一栏） */
const hasVideo = (item: Item) => item.source === 'video' || (TRANSCRIBED.includes(item.source) && item.media.some((one) => one.kind === 'video'));

/** 选着的里有电脑上拖进来的：都是一种写它的名字，混着写「原文件」 */
function originalsOf(items: readonly Item[]): Originals | undefined {
  const local = items.flatMap((item) => sourceById(item.source) ?? []).filter((source) => source.local);
  const [first] = local;
  if (!first) return undefined;
  return local.every((source) => source.id === first.id) ? { label: first.word, icon: first.icon } : { label: '原文件', icon: 'doc' };
}

export function itemMenu(items: readonly Item[], run: ItemMenuRun): MenuEntry[] {
  const [one] = items;
  if (!one) return [];
  const read = items.every((item) => item.read);
  const binned = items.every((item) => item.trashed);
  const many = items.length > 1;
  const starred = items.every((item) => item.starred);
  const withheld = items.every((item) => item.withheld);
  const single: MenuEntry[] =
    items.length === 1
      ? [
          { label: '打开', icon: 'eye', shortcut: keyText('toggle'), onSelect: () => run.open(one) },
          { label: originalLabel(sourceById(one.source)), icon: 'external', shortcut: keyText('original'), onSelect: () => run.original(one) },
          ...(sourceById(one.source)?.local ? [{ label: '在访达中显示', icon: 'folder', onSelect: () => run.reveal(one) } as const] : []),
          ...(one.authorId ? [{ label: '打开作者页', icon: 'person', onSelect: () => run.author(one) } as const] : []),
          { kind: 'separator' },
        ]
      : [];
  return [
    ...single,
    { label: read ? '标为未读' : '标为已读', icon: 'unread', shortcut: keyText('read'), onSelect: () => run.toggleRead(items) },
    { label: starred ? '取消标星' : '标星', icon: starred ? 'starFill' : 'star', shortcut: keyText('star'), onSelect: () => run.toggleStar(items) },
    { label: '放进分类', icon: 'tag', shortcut: keyText('file'), onSelect: () => run.file(items) },
    ...(!binned
      ? [{ label: '存到知识库', icon: 'book', shortcut: keyText('kb'), onSelect: () => run.kb(items) } as const]
      : []),
    ...(run.prompts && items.some(canGather) ? [{ label: '整理提示词', icon: 'prompt', onSelect: () => run.prompts!(items) } as const] : []),
    { label: many ? `复制 ${items.length} 条的路径给 AI` : '复制路径给 AI', icon: 'copy', shortcut: keyText('copy'), onSelect: () => run.copy(items) },
    ...itemFileEntries(run.files, items.length, {
      download: () => run.download(items),
      remove: () => run.removeFiles(items),
      export: (format, lines) => run.export(items, format, lines),
    }, !binned, exportTiers(items, run.files.converter === true), originalsOf(items)),
    ...(!binned && items.some(hasVideo) ? [{ label: '转写', icon: 'video', onSelect: () => run.transcribe(items) } as const] : []),
    ...(one.source === 'github' && !many && !binned 
      ? ([
          { label: '编辑介绍', icon: 'pencil', onSelect: () => run.editIntro(one) },
          { label: '生成中文介绍', icon: 'spark', onSelect: () => run.intro(one) },
        ] as const)
      : []),
    ...(!binned && items.every((item) => item.source === 'github')
      ? [{ label: many ? `重做 ${items.length} 个封面` : '重做封面', icon: 'paintbrush', onSelect: () => run.redraw(items) } as const]
      : []),
    ...(run.process && !binned ? [{ label: '立即处理', icon: 'moon', onSelect: () => run.process!(items) } as const] : []),
    ...(!binned
      ? [{ label: withheld ? '允许其他 AI 看' : '不给其他 AI 看', icon: withheld ? 'eye' : 'lock', onSelect: () => run.toggleWithheld(items) } as const]
      : []),
    { kind: 'separator' },
    ...(binned
      ? ([
          { label: items.every((item) => item.archived) ? '恢复' : '从废纸篓放回', icon: 'undo', onSelect: () => run.trash(items, true) },
          { label: many ? `彻底删除 ${items.length} 条` : '彻底删除', icon: 'trash', shortcut: keyText('trash'), danger: true, onSelect: () => run.purge(items) },
        ] as const)
      : ([
          ...(items.every((item) => item.source === 'github')
            ? [{ label: many ? `归档 ${items.length} 个项目` : '归档', icon: 'archive', onSelect: () => run.archive(items) } as const]
            : []),
          {
            label: many ? `将 ${items.length} 条移到废纸篓` : '移到废纸篓',
            icon: 'trash',
            shortcut: keyText('trash'),
            danger: true,
            onSelect: () => run.trash(items, false),
          },
        ] as const)),
  ];
}
