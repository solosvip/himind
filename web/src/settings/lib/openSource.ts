// 「关于」里列的开源软件：装进 himind 里、跟着应用一起发出去的（开发时才用的工具不算）。
// 后台存图片用 libwebp（app/Package.swift），窗口里的界面用 React（web/package.json 的 dependencies，scheduler 是 react-dom 带进来的），
// 视频的播放器用 Video.js（@videojs/react，打包进来的还有它自己的 core、store、utils、media 和 react-compiler-runtime），
// 备份用 restic（工具/取外部程序.sh 下的、放进 himind.app，第 27 张工单）。
// 加了、升了这些就改这里；小测试（openSource.test.ts）照 app/Package.resolved、web/package-lock.json、取外部程序.sh 核对，漏了、版本不对就变红。
export interface Component {
  name: string;
  version: string;
  license: string;
  /** 用在哪（一句话） */
  use: string;
  /** 许可证全文在哪 */
  url: string;
}

export const COMPONENTS: readonly Component[] = [
  { name: 'libwebp', version: '1.6.0', license: 'BSD 3-Clause', use: '将图片存储为 WebP', url: 'https://chromium.googlesource.com/webm/libwebp/+/refs/heads/main/COPYING' },
  { name: 'React', version: '19.3.1', license: 'MIT', use: '显示窗口界面', url: 'https://github.com/facebook/react/blob/main/LICENSE' },
  { name: 'React DOM', version: '19.3.1', license: 'MIT', use: '显示窗口界面', url: 'https://github.com/facebook/react/blob/main/LICENSE' },
  { name: 'scheduler', version: '0.28.0', license: 'MIT', use: '安排界面更新的顺序', url: 'https://github.com/facebook/react/blob/main/LICENSE' },
  { name: 'Video.js', version: '10.7.0', license: 'Apache 2.0', use: '播放视频', url: 'https://github.com/videojs/video.js/blob/main/LICENSE' },
  { name: 'react-compiler-runtime', version: '1.0.0', license: 'MIT', use: '播放器界面用到的运行时', url: 'https://github.com/facebook/react/blob/main/LICENSE' },
  { name: 'restic', version: '0.19.1', license: 'BSD 2-Clause', use: '加密备份，仅备份更改的内容', url: 'https://github.com/restic/restic/blob/master/LICENSE' },
];
