// 详情里一张图上点右键的「复制图内文字」：认过的直接拷走存好的字；没认过的先认这一张，认好了自己拷走（usePictureTexts 接着）。
import type { PictureWords, Shell } from '../../bridge';
import { showToast, type MenuEntry } from '../../parts';
import { readPictures } from './asked';

const LABEL = '复制图内文字';

export function pictureEntries(shell: Pick<Shell, 'transcribe' | 'copyText'>,
  { item, file, words }: { item: number; file: string; words?: PictureWords }): MenuEntry[] {
  if (words?.state === 'reading') return [{ label: '正在识别图内文字', icon: 'scan', disabled: true }];
  if (words?.state !== 'done') return [{ label: LABEL, icon: 'scan', onSelect: () => void readPictures(shell, item, [file], true) }];
  const text = words.text.trim();
  if (!text) return [{ label: '图内没有文字', icon: 'scan', disabled: true }];
  const copy = () => {
    shell.copyText(text);
    showToast('已复制图内文字', { icon: 'copy' });
  };
  return [{ label: LABEL, icon: 'scan', onSelect: copy }];
}
