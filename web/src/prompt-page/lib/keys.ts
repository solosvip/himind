// 这一页的按键。认键归全窗口那一处（外壳的 useWindowCommands），认出来转到这里；这一页在时它在这儿报到。
// 不归这一页的回 false：图片、视频那两面墙上 ↑↓ 照旧滚页面；空格也是，展开着视频的时候才是放、停。

export interface PageKeys {
  /** ← →、J K：换一条；没有展开着的回 false */
  step(by: 1 | -1): boolean;
  /** ↑ ↓：文字那一类换一条，别的回 false */
  move(by: 1 | -1): boolean;
  /** 给展开着的这条标星；复制它；移到废纸篓（在里面的是彻底删除） */
  star(): boolean;
  copy(): boolean;
  trash(): boolean;
  /** 空格：展开着的视频放、停；没有的回 false */
  play(): boolean;
  /** Esc：展开着的收起，再放开搜的、筛的；没有可退的回 false */
  back(): boolean;
}

let at: PageKeys | null = null;

export function onPromptKeys(keys: PageKeys): () => void {
  at = keys;
  return () => {
    if (at === keys) at = null;
  };
}

export function promptKey(key: string): boolean {
  if (!at) return false;
  if (key === 'next' || key === 'prev') return at.step(key === 'next' ? 1 : -1);
  if (key === 'down' || key === 'up') return at.move(key === 'down' ? 1 : -1);
  if (key === 'toggle') return at.play();
  return key === 'star' ? at.star() : key === 'copy' ? at.copy() : key === 'trash' ? at.trash() : false;
}

export const promptBack = (): boolean => at?.back() ?? false;
