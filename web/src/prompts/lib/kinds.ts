// 四类叫什么、侧栏里用什么图标。
import type { PromptKind } from '../../bridge';
import type { IconName } from '../../icons';

export const KIND_NAMES: Readonly<Record<PromptKind, string>> = { image: '图片', video: '视频', web: '前端', text: '文字' };
export const KIND_ICONS: Readonly<Record<PromptKind, IconName>> = { image: 'image', video: 'video', web: 'cat-code', text: 'page' };
