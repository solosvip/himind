// 详情里、放大看着的一张图上点右键的「复制图内文字」：认过的直接拷走存好的字；没认过的先认这一张，认好了自己拷走（pictureStore.ts）。
import type { MenuEntry } from '../../parts';
import { pictureStore, type PictureShell } from './pictureStore';

/** 哪一条的哪张图；不写文件名的是自己拖进来的图，那一条只有它 */
export interface PictureAt {
  item: number;
  file?: string;
}

const known = (shell: PictureShell, { item, file }: PictureAt) => {
  const list = pictureStore(shell).list(item);
  return file === undefined ? list?.[0] : list?.find((one) => one.file === file);
};

/** 认过了：图不在这台电脑上也拷得出来 */
export const readAlready = (shell: PictureShell, at: PictureAt) => known(shell, at)?.state === 'done';

export function pictureEntries(shell: PictureShell, at: PictureAt): MenuEntry[] {
  const one = known(shell, at);
  if (one?.state === 'reading') return [{ label: '正在识别图内文字', icon: 'scan', disabled: true }];
  if (one?.state === 'done' && !one.text.trim()) return [{ label: '图内没有文字', icon: 'scan', disabled: true }];
  return [{ label: '复制图内文字', icon: 'scan', onSelect: () => void pictureStore(shell).copy(at.item, at.file) }];
}
