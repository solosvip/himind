// 对一条提示词、一个合集能做的都在这里接上：复制、标星、换看原文和中文、打开原收藏、放回、删除，和它的菜单（promptMenu：右键、「更多」是同一份）。
// 改名、新建分类、换图的小面板：在墙上点右键的贴着那一格，展开着的、文字那一类右边那一栏的贴着「更多」。
// 一直是同一份：墙上几百格都拿着它，换一份就全要重画。
import { useMemo, useRef } from 'react';
import { MAX_NAME, MAX_PROMPT_TITLE, type Prompt, type WindowShell } from '../../bridge';
import { openMenu, openNamePanel, showToast, useContextMenu, type MenuAnchor } from '../../parts';
import {
  bundleOf, filledText, fillsIn, gatherAgain, inFace, isBundle, promptChanges, promptTranslating,
  type Bundle, type Face, type PromptChanges, type Prompts, type Shelf, type Translating,
} from '../../prompts';
import { openSwap } from './openSwap';
import { bundleMenu, promptMenu } from './promptMenu';

export interface PromptActs {
  onCopy(prompt: Prompt): void;
  onStar(prompt: Prompt): void;
  /** 换看原文、中文；还没有中文的当场翻，翻好了换过去 */
  onFace(prompt: Prompt, face: Face): void;
  /** 正在翻哪几条、翻到几成 */
  translating: Translating;
  /** 打开原来那条收藏 */
  onItem(prompt: Prompt): void;
  /** 「更多」 */
  onMore(prompt: Prompt, at: HTMLElement): void;
  /** 合集的「更多」 */
  onBundle(bundle: Bundle, at: HTMLElement): void;
  /** 去它在的那个合集：搜的、筛的放开。文字那一类照旧读着它，墙上的只摊开合集；合集已经散了的，去这一条 */
  onHome(prompt: Prompt): void;
  onPutBack(prompt: Prompt): void;
  /** 移到废纸篓；在里面的是彻底删除 */
  onRemove(prompt: Prompt): void;
}

export interface PromptActsInput {
  shell: WindowShell;
  prompts: Prompts;
  /** 眼前这一类怎么分的组 */
  shelves: readonly Shelf[];
  /** 展开着的收起来，收完了回话 */
  fold(id: number): Promise<void>;
  /** 摊开、收起一个合集，走完了回话 */
  turn(bundle: string, on: boolean): Promise<void>;
  onItem(prompt: Prompt): void;
  openTab(tab: string): void;
}

export function usePromptActs(input: PromptActsInput): { acts: PromptActs; changes: PromptChanges; context: ReturnType<typeof useContextMenu> } {
  const latest = useRef(input);
  latest.current = input;
  const { shell, prompts: { data, store } } = input;

  const made = useMemo(() => {
    const changes = promptChanges(shell, (id) => latest.current.fold(id)), translating = promptTranslating(shell);

    /** 接着改时面板贴着谁：原来那一处；它不画了（滚走了、收起来了）贴着墙上那一格，也不在眼前的贴着工具栏的标题 */
    const near = ({ id }: Prompt, at: HTMLElement) =>
      at.isConnected ? at : (document.querySelector<HTMLElement>(`.prompt-pane [data-prompt="${id}"]`) ?? document.querySelector<HTMLElement>('.prompt-kinds'));
    /** 改名；点别处时没存成的，提示条上能接着改 */
    const rename = (prompt: Prompt, at: HTMLElement | null, align: 'start' | 'end', draft?: string) =>
      at && openNamePanel(at, {
        title: '重命名', name: prompt.title, draft, label: `「${prompt.title}」的新名称`, longest: MAX_PROMPT_TITLE, align,
        onSave: (title, left) => changes.retitle(prompt, title, left ? () => rename(prompt, near(prompt, at), align, title) : undefined),
      });
    const moveToNew = (prompt: Prompt, at: HTMLElement | null, align: 'start' | 'end', draft?: string) =>
      at && openNamePanel(at, {
        title: '新建分类', draft, label: '新分类的名称', placeholder: '分类名称', longest: MAX_NAME, saveLabel: '新建并移入', align,
        onSave: (name, left) => changes.moveToNew(prompt, name, left ? () => moveToNew(prompt, near(prompt, at), align, name) : undefined),
      });
    const reveal = async (prompt: Prompt) => {
      const done = await shell.prompts.reveal(prompt.id);
      if (!done.ok) showToast(done.reason === 'offline' ? '无法连接后台，无法在访达中显示' : `无法在访达中显示：${done.message}`, { icon: 'alert' });
    };

    const again = ({ item }: Prompt) => item !== null && void gatherAgain(shell, item, () => latest.current.openTab('AI 功能'));

    const acts: PromptActs = {
      translating,
      onCopy: (prompt) => shell.copyText(filledText(prompt, fillsIn(prompt, store.get().fills.get(prompt.id)))),
      onStar: (prompt) => void changes.star(prompt),
      onFace({ id, chinese }, face) {
        if (chinese || face === 'original') store.look(id, face);
        else void translating.run(id, () => latest.current.openTab('AI 功能'));
      },
      onItem: (prompt) => latest.current.onItem(prompt),
      onMore: (prompt, at) => open(prompt, at, at, 'end'),
      onBundle: (bundle, at) => openBundle(bundle, at, 'end'),
      onHome(prompt) {
        const { kind, id } = prompt, key = bundleOf(prompt), its = data.get().prompts.filter((one) => bundleOf(one) === key);
        const home = its.length > 1 ? key : null;
        if (home && kind !== 'text') store.toBundle(kind, home);
        else store.show(kind, id, home);
      },
      onPutBack: (prompt) => void changes.putBack(prompt),
      onRemove: (prompt) => void changes.remove(prompt),
    };
    /** target：右键点的那一格；at：小面板贴着哪 */
    const open = (prompt: Prompt, from: MenuAnchor, at: HTMLElement, align: 'start' | 'end', target?: HTMLElement) =>
      openMenu(from, promptMenu(prompt, data.get().categories, translating.get().has(prompt.id), {
        copy: () => {
          acts.onCopy(prompt);
          showToast('已复制', { icon: 'copy' });
        },
        face: (to) => {
          // 看得见它换、翻到几成
          if (store.get().open !== prompt.id) store.set({ open: prompt.id });
          acts.onFace(prompt, to);
        },
        star: () => acts.onStar(prompt),
        rename: () => rename(prompt, at, align),
        move: (to) => void changes.move(prompt, to),
        moveToNew: () => moveToNew(prompt, at, align),
        swap: () => void openSwap({ prompt, changes, align, at: () => near(prompt, at), spot: target && 'x' in from ? { x: from.x } : undefined }),
        origin: () => acts.onItem(prompt),
        reveal: () => void reveal(prompt),
        again: () => again(prompt),
        remove: () => acts.onRemove(prompt),
        putBack: () => acts.onPutBack(prompt),
      }), { align, target });

    const openBundle = (bundle: Bundle, from: MenuAnchor, align: 'start' | 'end', target?: HTMLElement) => {
      const { key, prompts: [first] } = bundle, spread = store.get().spread.includes(key), turn = (on: boolean) => latest.current.turn(key, on);
      openMenu(from, bundleMenu(bundle, spread, {
        turn: () => void turn(!spread),
        origin: () => acts.onItem(first!),
        again: () => again(first!),
        // 摊开着的先收起来，看得见它是从哪一格拿走的
        remove: () => void turn(false).then(() => changes.removeBundle(bundle)),
      }), { align, target });
    };

    /** 点在哪一条（正看着的那一份）、哪个合集上：写着 data-prompt、data-bundle 的那一格、那一块 */
    const spotOf = (target: Element) => {
      const spot = target.closest<HTMLElement>('[data-prompt], [data-bundle]'), id = Number(spot?.dataset.prompt), { prompts, trash } = data.get();
      const found = [...prompts, ...trash].find((one) => one.id === id), prompt = found && inFace(found, store.get());
      const bundle = latest.current.shelves.flatMap((one) => one.cells).filter(isBundle).find((one) => one.key === spot?.dataset.bundle);
      return spot && (prompt || bundle) ? { spot, prompt, bundle } : null;
    };
    return { changes, acts, open, openBundle, spotOf };
  }, [shell, data, store]);

  const context = useContextMenu((point, _extra, target) => {
    const { spot, prompt, bundle } = made.spotOf(target)!, more = spot.querySelector<HTMLElement>('[data-prompt-more]');
    if (prompt) made.open(prompt, point, more ?? spot, more ? 'end' : 'start', more ? undefined : spot);
    else made.openBundle(bundle!, point, more ? 'end' : 'start', more ? undefined : spot);
  }, (target) => made.spotOf(target) !== null);
  return { acts: made.acts, changes: made.changes, context };
}
