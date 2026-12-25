// 要下、要导出的里面有离了下载工具下不来的视频、工具还没下过时：工具不打进安装包，后台说要先下（reason tools）时问一句，答应了才下
// （和转写时问的一样，askYouTubeTools）。导出 YouTube 视频（YouTube这条线第 09 张），下载、补下载、导出哔哩哔哩视频（哔哩哔哩这条线第 06 张）都走这里；
// 是哪种视频要用照后台说的那句认。两样都行、得选一个，用选择框（强调色的按钮，不是红的）；说法照 DESIGN.md「十五、界面文字」。
import { BILI_TOOLS_NEED } from '../../bridge';
import { askConfirm } from '../../parts';

export function askTools(said: string, then: '下载' | '导出'): Promise<boolean> {
  const [site, tool, title] = said === BILI_TOOLS_NEED ? ['哔哩哔哩', '视频下载工具', '先下载视频下载工具？'] : [' YouTube ', ' YouTube 工具', '先下载 YouTube 工具？'];
  return askConfirm({
    title,
    facts: [['大小', '约 80 MB']],
    detail: `${then}${site}视频前需下载${tool}。只需下载一次，之后 himind 会自动更新。`,
    confirmLabel: then === '导出' ? '下载并导出' : '下载',
    tone: 'choice',
  });
}
