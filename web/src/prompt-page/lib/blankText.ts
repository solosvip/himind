// 四类空着时各说什么：怎么才会有。没给「自动归类」选模型的不会自己认，要在收藏里点。
// 不是没有、是全收在成套的里头的（几张图都拿去做了片子），说去哪儿找。
import type { PromptKind } from '../../bridge';
import { KIND_NAMES } from '../../prompts';

const BLANK: Readonly<Record<PromptKind, { title: string; from: string; what: string }>> = {
  image: { title: '还没有图片提示词', from: '带有提示词的内容', what: '图片和提示词' },
  video: { title: '还没有视频提示词', from: '带有提示词的内容', what: '视频和提示词' },
  web: { title: '还没有前端提示词', from: '带有做网页、做界面等提示词的内容', what: '画面和提示词' },
  text: { title: '还没有文字提示词', from: '带有写作、写代码等提示词的内容', what: '提示词' },
};

export function blankText(kind: PromptKind, manual: boolean, inSets = false): { title: string; note: string } {
  if (inSets) return { title: `${KIND_NAMES[kind]}提示词都在成套的提示词中`, note: '点开标有「共几步」的提示词，可以查看和复制每一步。' };
  const { title, from, what } = BLANK[kind];
  return { title, note: manual ? `在收藏的右键菜单中选择「整理提示词」后，${what}会显示在这里。` : `收藏${from}后，${what}会自动显示在这里。` };
}
