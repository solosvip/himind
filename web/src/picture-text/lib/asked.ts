// 叫后台认图里的字；图上右键要拷、还没认过的那一张记着，认好了由「图片文字」那一行拷走、说一声。
import type { Shell } from '../../bridge';
import { showToast } from '../../parts';

const single = new Set<string>();
const keyOf = (item: number, file: string) => `${item}/${file}`;

export async function readPictures(shell: Pick<Shell, 'transcribe'>, item: number, files: readonly string[], one = false): Promise<void> {
  if (one) for (const file of files) single.add(keyOf(item, file));
  const reply = await shell.transcribe.pictures(item, files);
  if (reply.ok) return;
  for (const file of files) single.delete(keyOf(item, file));
  showToast(reply.reason === 'offline' ? '无法连接后台，未能识别图片文字' : `未能识别图片文字：${reply.message}`, { icon: 'alert' });
}

/** 这一张等着拷走，刚认好：只回一次 true */
export const takeSingle = (item: number, file: string) => single.delete(keyOf(item, file));
