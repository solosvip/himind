// 推文详情里的「图片文字」那一行（picture-text 模块）：列哪些图在 detailPictures，点卡片里的小图滚回正文里那一张（只在这一条的详情里找）。
import { useCallback, useMemo, type ReactNode, type RefObject } from 'react';
import type { Detail, Shell } from '../../bridge';
import { usePictureTexts } from '../../picture-text';
import { detailPictures } from './detailPictures';

export function useDetailPictures(shell: Shell, item: number, detail: Detail | null, root: RefObject<HTMLElement | null>): ReactNode {
  const pictures = useMemo(() => (detail ? detailPictures(detail) : []), [detail]);
  const show = useCallback((file: string) => {
    root.current?.querySelector(`[data-picture="${CSS.escape(file)}"]`)?.scrollIntoView({ block: 'center', behavior: 'smooth' });
  }, [root]);
  return usePictureTexts(shell, item, pictures, show);
}
