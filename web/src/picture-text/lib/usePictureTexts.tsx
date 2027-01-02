// 「图片文字」那一行连认不认一起：列哪些图、怎么滚回那张图由用它的地方交进来；一张能认的图都没有的，这一行不出（回 null）。
// 图上右键「复制图内文字」时还没认过的那一张，认好了在这里拷走、说一声。
import { useEffect, useState, type ReactNode } from 'react';
import type { Shell } from '../../bridge';
import { showToast } from '../../parts';
import { readPictures, takeSingle } from './asked';
import { hasWords, type PictureText } from './look';
import { PictureTexts } from './PictureTexts';

export function usePictureTexts(shell: Shell, item: number, pictures: readonly PictureText[], onShow: (file: string) => void): ReactNode {
  const [busy, setBusy] = useState(false), [openAt, setOpenAt] = useState<{ file: string } | null>(null);
  useEffect(() => {
    for (const one of pictures) {
      if (!one.words || one.words.state === 'reading' || !takeSingle(item, one.file)) continue;
      if (!hasWords(one)) {
        const failed = one.words.state === 'failed';
        showToast(failed ? '未能识别图内文字' : '图内没有文字', { icon: failed ? 'alert' : 'info' });
        continue;
      }
      shell.copyText(one.words.text.trim());
      showToast('已复制图内文字', { icon: 'copy', actions: [{ label: '查看', onClick: () => setOpenAt({ file: one.file }) }] });
    }
  }, [item, pictures]);
  if (!pictures.length) return null;
  const copy = (text: string) => {
    shell.copyText(text);
    showToast('已复制', { icon: 'copy' });
  };
  const read = async (files: string[]) => {
    setBusy(true);
    await readPictures(shell, item, files);
    setBusy(false);
  };
  return <PictureTexts key={item} {...{ pictures, busy, openAt, onShow }} onRead={(files) => void read(files)} onCopy={copy} />;
}
