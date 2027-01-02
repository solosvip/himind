// 公众号、普通网页下面「图片文字」那一行（图片文字第 01 张，picture-text 模块）。点卡片里的小图：看着正文的滚回那一张；
// 看着原版的，图在另一个框里滚不过去，放大来看。
import type { ReactNode } from 'react';
import type { Item, Shell } from '../../bridge';
import { showPicture, usePictureTexts } from '../../picture-text';
import { saveName, viewImages } from '../../viewer';

export const usePageTexts = (shell: Shell, item: Item): ReactNode =>
  usePictureTexts(shell, item.id, (one) => {
    if (showPicture(document.querySelector('.article-text, .web-detail'), one) || one.src === null) return;
    viewImages([{ src: one.src, width: 0, height: 0, name: saveName(item.authorHandle, item.publishedAt, one.n, one.n) }], 0, null);
  });
