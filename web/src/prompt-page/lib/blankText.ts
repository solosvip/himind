// 四类空着时各说什么：怎么才会有。没给「自动归类」选模型的不会自己认，要在收藏里点。
import type { PromptKind } from '../../bridge';

const BLANK: Readonly<Record<PromptKind, { title: string; from: string; what: string }>> = {
  image: { title: '还没有图片提示词', from: '带有提示词的内容', what: '图片和提示词' },
  video: { title: '还没有视频提示词', from: '带有提示词的内容', what: '视频和提示词' },
  web: { title: '还没有前端提示词', from: '带有做网页、做界面等提示词的内容', what: '画面和提示词' },
  text: { title: '还没有文字提示词', from: '带有写作、写代码等提示词的内容', what: '提示词' },
};

export function blankText(kind: PromptKind, manual: boolean): { title: string; note: string } {
  const { title, from, what } = BLANK[kind];
  return { title, note: manual ? `在收藏的右键菜单中选择「整理提示词」后，${what}会显示在这里。` : `收藏${from}后，${what}会自动显示在这里。` };
}
