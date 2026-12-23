// 用这台 Mac 默认打开这种文件的程序打开拖进来的那份原件（视频、图片、文件）：详情工具栏、菜单、O 键、放不了的视频那颗按钮都走这里。
// 只给编号，原件在哪外框问后台；打不开（挪走了、删了、后台没开）提示条说为什么。
import type { Shell } from '../../bridge';
import { showToast } from '../../parts';

export async function openFile(shell: Shell, id: number): Promise<void> {
  const opened = await shell.openOriginal(id);
  if (!opened.ok) showToast(opened.message, { icon: 'alert' });
}
