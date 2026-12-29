// 一条提示词的菜单（提示词第 06 张）：右键、「更多」是同一份。
// 平时：复制、标星；重命名、移到（这一类的别的分类、新建一个，或者归到另外两类）、更换图片；打开原收藏、在访达中显示、重新整理；移到废纸篓。
// 外文的在「复制」下面多一项：翻译为中文，有了中文的换着看（提示词第 08 张）。
// 废纸篓里的：复制、打开原收藏、在访达中显示；放回、彻底删除。
// 合集的（bundleMenu，提示词第 07 张）：展开、收起；打开原收藏、重新整理；整个移到废纸篓。
import { PROMPT_KINDS, type Prompt, type PromptCategory, type PromptKind } from '../../bridge';
import type { MenuEntry } from '../../parts';
import { faceOf, hasFaces, KIND_NAMES, type Bundle, type Face } from '../../prompts';
import { keyText } from '../../shortcuts';
import { swapName } from './swapWords';

export interface PromptMenuRun {
  copy(): void;
  /** 换看这一份；还没有中文的先翻 */
  face(to: Face): void;
  star(): void;
  rename(): void;
  move(to: PromptCategory): void;
  /** 新建一个分类，放进去 */
  moveToNew(): void;
  /** 图配错了，换成原文里的另一张；还空着的补上一张 */
  swap(): void;
  /** 打开它原来那条收藏；收藏没有了的，打开原网页 */
  origin(): void;
  reveal(): void;
  /** 把原来那条收藏重新整理一遍 */
  again(): void;
  /** 移到废纸篓；已经在里面的是彻底删除 */
  remove(): void;
  putBack(): void;
}

const LINE: MenuEntry = { kind: 'separator' };

/** 它从哪来，点了去哪：收藏还在的去那条收藏，彻底删了的去原网页；都没有的点不了 */
export function originOf({ item, url }: Pick<Prompt, 'item' | 'url'>): { label: string; gone: boolean } {
  if (item !== null) return { label: '打开原收藏', gone: false };
  return /^https?:/.test(url) ? { label: '打开原网页', gone: false } : { label: '原收藏已删除', gone: true };
}

/** 归到另一类时进哪个分类：有同名的进同名的，没有的进「其他」 */
export function homeIn(kind: PromptKind, { category }: Pick<Prompt, 'category'>, categories: readonly PromptCategory[]): PromptCategory | undefined {
  const name = categories.find((one) => one.id === category)?.name, its = categories.filter((one) => one.kind === kind);
  return its.find((one) => one.name === name) ?? its.find((one) => one.rest);
}

export interface BundleMenuRun {
  /** 摊开、收起 */
  turn(): void;
  origin(): void;
  again(): void;
  /** 里面的全移到废纸篓 */
  remove(): void;
}

export function bundleMenu({ prompts }: Bundle, spread: boolean, run: BundleMenuRun): MenuEntry[] {
  const [first] = prompts, { label, gone } = originOf(first!);
  return [
    { label: spread ? '收起合集' : '展开合集', icon: spread ? 'up' : 'down', onSelect: run.turn },
    LINE,
    { label, icon: 'external', disabled: gone, onSelect: run.origin },
    { label: '重新整理', icon: 'retry', disabled: first!.item === null, onSelect: run.again },
    LINE,
    { label: '移到废纸篓', icon: 'trash', danger: true, onSelect: run.remove },
  ];
}

/** 外文的：看着中文时回到原文，看着原文时换成中文，还没有中文的翻译 */
function faceItem(prompt: Prompt, busy: boolean, turn: PromptMenuRun['face']): MenuEntry[] {
  if (!hasFaces(prompt)) return [];
  const back = faceOf(prompt) === 'chinese', label = busy ? '正在翻译' : back ? '显示原文' : prompt.chinese ? '显示中文' : '翻译为中文';
  return [{ label, icon: 'cat-translate', disabled: busy, onSelect: () => turn(back ? 'original' : 'chinese') }];
}

/** prompt 是正看着的那一份；busy：正在翻成中文 */
export function promptMenu(prompt: Prompt, categories: readonly PromptCategory[], busy: boolean, run: PromptMenuRun): MenuEntry[] {
  const { kind, category, item, starred, trashed } = prompt, origin = originOf(prompt), face = faceItem(prompt, busy, run.face);
  const copy: MenuEntry = { label: '复制提示词', icon: 'copy', shortcut: keyText('copy'), onSelect: run.copy };
  const source: MenuEntry[] = [
    { label: origin.label, icon: 'external', disabled: origin.gone, onSelect: run.origin },
    { label: '在访达中显示', icon: 'folder', onSelect: run.reveal },
  ];
  const remove = { icon: 'trash', shortcut: keyText('trash'), danger: true, onSelect: run.remove } as const;
  if (trashed) {
    return [copy, ...face, LINE, ...source, LINE, { label: '从废纸篓放回', icon: 'undo', onSelect: run.putBack }, { ...remove, label: '彻底删除' }];
  }
  const own = categories.filter((one) => one.kind === kind);
  const others = PROMPT_KINDS.filter((one) => one !== kind).flatMap((one): MenuEntry[] => {
    const to = homeIn(one, prompt, categories);
    return to ? [{ label: `${KIND_NAMES[one]}提示词`, value: to.name, onSelect: () => run.move(to) }] : [];
  });
  const places: MenuEntry[] = [
    ...own.map((one): MenuEntry => ({ label: one.name, radio: true, checked: one.id === category, onSelect: () => run.move(one) })),
    LINE, { label: '新建分类', onSelect: run.moveToNew }, LINE, ...others,
  ];
  // 文字那一类没有画面
  const picture: MenuEntry[] = kind === 'text' ? [] : [
    { label: swapName(prompt), icon: 'image', disabled: item === null, detail: item === null ? '原收藏已删除' : undefined, onSelect: run.swap },
  ];
  return [
    copy,
    ...face,
    { label: starred ? '取消标星' : '标星', icon: starred ? 'starFill' : 'star', shortcut: keyText('star'), onSelect: run.star },
    LINE,
    { label: '重命名', icon: 'pencil', onSelect: run.rename },
    { label: '移到', icon: 'arrowRight', submenu: places },
    ...picture,
    LINE,
    ...source,
    { label: '重新整理', icon: 'retry', disabled: item === null, onSelect: run.again },
    LINE,
    { ...remove, label: '移到废纸篓' },
  ];
}
