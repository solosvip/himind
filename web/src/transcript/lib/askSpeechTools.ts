// 声音不在本机、要临时下来才能转的视频，头一回点「转写」：YouTube 工具不打进安装包，后台说要先下（reason tools）时问一句，答应了才下
// （2026-12-17 用户在问答台补充的要求）。没有字幕的 YouTube 视频（YouTube这条线第 08 张）、没下到本机的哔哩哔哩视频（哔哩哔哩这条线第 08 张）
// 都走这里，是哪种照后台说的那句认。两样都行、得选一个，用选择框（强调色的按钮，不是红的）；说法照 DESIGN.md「十五、界面文字」。
import { BILI_TRANSCRIBE_NEED } from '../../bridge';
import { askConfirm } from '../../parts';

export function askSpeechTools(said: string): Promise<boolean> {
  const bili = said === BILI_TRANSCRIBE_NEED;
  const why = bili ? '转写哔哩哔哩视频前需下载视频下载工具。' : '此视频没有字幕，转写前需下载 YouTube 工具。';
  return askConfirm({
    title: bili ? '先下载视频下载工具？' : '先下载 YouTube 工具？',
    facts: [['大小', '约 80 MB']],
    detail: `${why}只需下载一次，之后 himind 会自动更新。`,
    confirmLabel: '下载并转写',
    tone: 'choice',
  });
}
