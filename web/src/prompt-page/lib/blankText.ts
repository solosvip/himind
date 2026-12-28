// 三类空着时各说什么。
import type { PromptKind } from '../../bridge';

export const BLANK: Readonly<Record<PromptKind, { title: string; note: string }>> = {
  image: { title: '还没有图片提示词', note: '收藏带有提示词的内容后，图片和提示词会自动显示在这里。' },
  video: { title: '还没有视频提示词', note: '收藏带有提示词的内容后，视频和提示词会自动显示在这里。' },
  text: { title: '还没有文字提示词', note: '收藏带有写作、编程等提示词的内容后，提示词会自动显示在这里。' },
};
