// 凭它写的一条左边放什么、是谁说的：收藏是作者的头像，知识库、提示词、网页是一个图标块。
import type { ReportSource } from '../../bridge';
import type { IconName } from '../../icons';
import { ItemFace } from '../../item-list';
import { Avatar, type AvatarSize } from '../../parts';
import { dateText } from '../../shared';
import { sourceById } from '../../sources';

const ICONS: Record<ReportSource['kind'], IconName> = { topic: 'ginkgo', entry: 'library', prompt: 'prompt', report: 'doc', item: 'page', web: 'globe' };
const NAMES: Record<ReportSource['kind'], string> = { topic: '知识库', entry: '知识库', prompt: '提示词', report: '报告', item: '收藏', web: '网页' };

export function SourceFace({ source: { item, kind }, size }: { source: ReportSource; size: AvatarSize }) {
  return item ? <ItemFace {...{ item, size }} /> : <Avatar src={null} name="" icon={ICONS[kind]} size={size} />;
}

/** 谁说的，和后面那行淡字：哪个平台、哪天发的；知识库的写在树上哪儿，网页只写哪个网站 */
export function whoSaid({ item, kind, note, title }: ReportSource, now: Date): { name: string; where: string | null } {
  if (kind === 'web') return { name: note ?? NAMES.web, where: null };
  if (!item) return { name: kind === 'item' ? title : NAMES[kind], where: note };
  const site = sourceById(item.source)?.name, date = dateText(item.publishedAt, now);
  return item.authorName ? { name: item.authorName, where: [site, date].filter(Boolean).join(' · ') } : { name: site ?? title, where: date };
}
