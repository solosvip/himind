// 「图片文字」那一行连认不认一起：列哪些图照后台那一份名单，怎么滚回那张图由用它的地方交进来；一张能认的图都没有的，这一行不出（回 null）。
import { useCallback, useEffect, useState, useSyncExternalStore, type ReactNode } from 'react';
import type { ItemPicture } from '../../bridge';
import { showToast } from '../../parts';
import { pictureStore, type PictureShell } from './pictureStore';
import { PictureTexts } from './PictureTexts';

export function usePictureTexts(shell: PictureShell, item: number, onShow: (picture: ItemPicture) => void): ReactNode {
  const store = pictureStore(shell), [busy, setBusy] = useState(false);
  const pictures = useSyncExternalStore(store.subscribe, useCallback(() => store.list(item), [store, item]));
  const opened = useSyncExternalStore(store.subscribe, useCallback(() => store.opened, [store]));
  useEffect(() => store.watch(item), [store, item]);
  if (!pictures?.length) return null;
  const copy = (text: string) => {
    shell.copyText(text);
    showToast('已复制', { icon: 'copy' });
  };
  const read = async (files: string[]) => {
    setBusy(true);
    await store.read(item, files);
    setBusy(false);
  };
  const openAt = opened?.item === item ? opened : null;
  return <PictureTexts key={item} {...{ pictures, busy, openAt, onShow }} onRead={(files) => void read(files)} onCopy={copy} />;
}
