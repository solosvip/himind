// 窗口这一级的命令（DESIGN.md「交互」）：快捷键、外框菜单栏「显示」那几项，都走同一份 run。
// 快捷键网页先接（shortcuts.ts 认键）；没接住的（焦点不在网页上）外框菜单栏再接，点了告诉网页同一个名字。
// 菜单栏那几项怎么写、点不点得了，跟着 menu 变就告诉外框。Esc 一层层退（浮着的侧栏、铺满、详情）由 run.escape 定。
// 列表的按键（↑↓ J K、空格、↩，listKeys.ts 认）交给 run.list，它回 false 的（提示词那一页没有要做的）留给浏览器：↑↓ 照旧滚页面；菜单、确认框开着时不接。
// 菜单、确认框接住的按键（defaultPrevented）不算。
// ⌘Z、⌘A、⌘C 焦点在输入框里时永远归输入框，不管在设置里给了谁：还归「撤销」「全选」时不接（浏览器、真窗口里是外框菜单栏那两项撤、全选打的字）；
// 改给别的以后菜单栏没有这两个键了，这里替输入框撤、全选。
// ⌘C 选着字（详情里拖着选了一段）时不接：浏览器拷贝那段字；没选字才是复制路径给 AI（第 17 张工单，和新原型一样）。
// 「?」（查看快捷键）在哪一页都认，打字时不认。
// 外框叫网页打开哪一条（插件提示里点了「在 himind 里看」，Shell.onShow）：到它那个来源、打开它，和 ⌘K 里搜到的回车一样（run.reach）；
// 不认得的来源不去（链接是外面来的）；来源照后台说的这一条在哪（小绿书的链接写的是公众号）。
import { useEffect, useRef } from 'react';
import type { Command, MenuState, Shell } from '../../bridge';
import { isComposing, layerOpen } from '../../parts';
import { comboOf, menuKeys, useKeymap } from '../../shortcuts';
import { sourceById } from '../../sources';
import { focusOf, listKeyFor, type ListKey } from './listKeys';
import { reachItem } from '../../nav';
import { commandFor } from './shortcuts';

/** wall：列表是图片墙，多认几个键（listKeys.ts） */
export type WindowRun = Record<Command, () => void> & {
  escape(): void;
  /** 回 false 是没有要做的 */
  list(key: ListKey): unknown;
  help(): void;
  reach(page: string, id: number): void;
  /** 现在是不是图片墙：← → 走前后一张 */
  wall: boolean;
};

export function useWindowCommands(shell: Shell, run: WindowRun, menu: Omit<MenuState, 'keys'>) {
  const latest = useRef(run);
  latest.current = run;

  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type === 'command') latest.current[event.name]();
      }),
    [shell],
  );

  useEffect(
    () =>
      shell.onShow(({ source, item }) => {
        if (!sourceById(source)) return;
        // 插件只认平台：存的是小绿书，链接上写的还是公众号（公众号这条线第 19 张）。先问后台这一条在哪个来源，问不到照链接上写的去
        void shell.lookup([item]).then((result) => {
          const found = result.ok ? result.value[0]?.source : undefined;
          reachItem((page, id) => latest.current.reach(page, id), found && sourceById(found) ? found : source, item);
        });
      }),
    [shell],
  );

  const { sidebar, full, canFull, back, forward } = menu;
  const keymap = useKeymap();
  useEffect(() => shell.reportMenu({ sidebar, full, canFull, back, forward, keys: menuKeys(keymap) }), [shell, sidebar, full, canFull, back, forward, keymap]);

  useEffect(() => {
    const key = (event: KeyboardEvent) => {
      // 拼音打到一半按的键是给输入法的（Esc 取消拼音不是退一层）
      if (event.defaultPrevented || isComposing(event)) return;
      const command = commandFor(event);
      const combo = comboOf(event);
      const edit = focusOf(event.target) === 'typing' && combo !== null ? EDITING[combo] : undefined;
      if (combo === 'cmd+KeyC' && (edit || textPicked())) return;
      if (edit) {
        if (command === edit) return;
        event.preventDefault();
        document.execCommand(edit);
      } else if (command) {
        event.preventDefault();
        latest.current[command]();
      } else if (document.fullscreenElement) {
        // 视频全屏着：Esc 是退出全屏，别的键归播放器，不在看不见的列表上换条、标星、退详情
        return;
      } else if (event.key === 'Escape' && !event.metaKey && !event.altKey) {
        latest.current.escape();
      } else if (!layerOpen()) {
        const key = listKeyFor(event, focusOf(event.target), latest.current.wall);
        if (!key) return;
        if (key === 'help') latest.current.help();
        else if (latest.current.list(key) === false) return;
        event.preventDefault();
      }
    };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, []);
}

/** 输入框里永远归输入框的键：撤、全选、拷贝打的字 */
const EDITING: Record<string, 'undo' | 'selectAll' | 'copy'> = { 'cmd+KeyZ': 'undo', 'cmd+KeyA': 'selectAll', 'cmd+KeyC': 'copy' };

/**
 * 页面里选着一段字。焦点在框里（公众号原版）时窗口这边留着的不算：框里选着字时 ⌘C 框里自己拷，交过来就是框里没选，该复制路径
 */
const textPicked = () => document.activeElement?.tagName !== 'IFRAME' && (window.getSelection()?.toString().trim() ?? '') !== '';
