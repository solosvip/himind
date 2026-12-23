// 导出的里面有 YouTube 视频、YouTube 工具还没下时（YouTube这条线第 09 张）：工具不打进安装包，后台说要先下（reason tools）时问一句，
// 答应了才下（和转写时问的一样，askYouTubeTools）。两样都行、得选一个，用选择框（强调色的按钮，不是红的）；说法照 DESIGN.md「十五、界面文字」。
import { askConfirm } from '../../parts';

export const askExportTools = (): Promise<boolean> =>
  askConfirm({
    title: '先下载 YouTube 工具？',
    facts: [['大小', '约 80 MB']],
    detail: '导出 YouTube 视频前需下载 YouTube 工具。只需下载一次，之后 himind 会自动更新。',
    confirmLabel: '下载并导出',
    tone: 'choice',
  });
