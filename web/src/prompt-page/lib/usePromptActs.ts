// 对一条提示词能做的都在这里接上：复制、标星、打开原收藏、放回、删除，和它的菜单（promptMenu：右键、「更多」是同一份）。
// 改名、新建分类的小面板：在墙上点右键的贴着那一格，展开着的、文字那一类右边那一栏的贴着「更多」。
// 一直是同一份：墙上几百格都拿着它，换一份就全要重画。
import { useMemo, useRef } from 'react';
import { MAX_NAME, MAX_PROMPT_TITLE, type Prompt, type WindowShell } from '../../bridge';
import { openMenu, openNamePanel, showToast, useContextMenu, type MenuAnchor } from '../../parts';
import { filledText, gatherAgain, promptChanges, type PromptChanges, type Prompts } from '../../prompts';
import { promptMenu } from './promptMenu';

export interface PromptActs {
  onCopy(prompt: Prompt): void;
  onStar(prompt: Prompt): void;
  /** 打开原来那条收藏 */
  onItem(prompt: Prompt): void;
  /** 「更多」 */
  onMore(prompt: Prompt, at: HTMLElement): void;
  onPutBack(prompt: Prompt): void;
  /** 移到废纸篓；在里面的是彻底删除 */
  onRemove(prompt: Prompt): void;
}

export interface PromptActsInput {
  shell: WindowShell;
  prompts: Prompts;
  /** 展开着的收起来，收完了回话 */
  fold(id: number): Promise<void>;
  onItem(prompt: Prompt): void;
  openTab(tab: string): void;
}

export function usePromptActs(input: PromptActsInput): { acts: PromptActs; changes: PromptChanges; context: ReturnType<typeof useContextMenu> } {
  const latest = useRef(input);
  latest.current = input;
  const { shell, prompts: { data, store } } = input;

  const made = useMemo(() => {
    const changes = promptChanges(shell, (id) => latest.current.fold(id));

    /** 接着改时面板贴着谁：原来那一处；它不画了（滚走了、收起来了）贴着墙上那一格，也不在眼前的贴着工具栏的标题 */
    const near = ({ id }: Prompt, at: HTMLElement) =>
      at.isConnected ? at : (document.querySelector<HTMLElement>(`.prompt-pane [data-prompt="${id}"]`) ?? document.querySelector<HTMLElement>('.prompt-title'));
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

    const acts: PromptActs = {
      onCopy: (prompt) => shell.copyText(filledText(prompt, store.get().fills.get(prompt.id))),
      onStar: (prompt) => void changes.star(prompt),
      onItem: (prompt) => latest.current.onItem(prompt),
      onMore: (prompt, at) => open(prompt, at, at, 'end'),
      onPutBack: (prompt) => void changes.putBack(prompt),
      onRemove: (prompt) => void changes.remove(prompt),
    };
    /** target：右键点的那一格；at：小面板贴着哪 */
    const open = (prompt: Prompt, from: MenuAnchor, at: HTMLElement, align: 'start' | 'end', target?: HTMLElement) =>
      openMenu(from, promptMenu(prompt, data.get().categories, {
        copy: () => {
          acts.onCopy(prompt);
          showToast('已复制', { icon: 'copy' });
        },
        star: () => acts.onStar(prompt),
        rename: () => rename(prompt, at, align),
        move: (to) => void changes.move(prompt, to),
        moveToNew: () => moveToNew(prompt, at, align),
        origin: () => acts.onItem(prompt),
        reveal: () => void reveal(prompt),
        again: () => prompt.item !== null && void gatherAgain(shell, prompt.item, () => latest.current.openTab('AI 功能')),
        remove: () => acts.onRemove(prompt),
        putBack: () => acts.onPutBack(prompt),
      }), { align, target });

    /** 点在哪一条上：写着 data-prompt 的那一格、那一块 */
    const spotOf = (target: Element) => {
      const spot = target.closest<HTMLElement>('[data-prompt]'), id = Number(spot?.dataset.prompt), { prompts, trash } = data.get();
      const prompt = [...prompts, ...trash].find((one) => one.id === id);
      return spot && prompt ? { spot, prompt } : null;
    };
    return { changes, acts, open, spotOf };
  }, [shell, data, store]);

  const context = useContextMenu((point, _extra, target) => {
    const { spot, prompt } = made.spotOf(target)!, more = spot.querySelector<HTMLElement>('[data-prompt-more]');
    if (more) made.open(prompt, point, more, 'end');
    else made.open(prompt, point, spot, 'start', spot);
  }, (target) => made.spotOf(target) !== null);
  return { acts: made.acts, changes: made.changes, context };
}
