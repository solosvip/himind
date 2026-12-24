// 条目类型的图标：进知识库小窗的预览里用。认不得的类型用文档。
import type { IconName } from '../../icons';

const TYPE_ICON: Record<string, IconName> = { 深度参考: 'doc', 产品档案: 'cloud', 概念档案: 'spark', 'GitHub 项目档案': 'folder' };

export const typeIcon = (type: string): IconName => TYPE_ICON[type] ?? 'doc';
