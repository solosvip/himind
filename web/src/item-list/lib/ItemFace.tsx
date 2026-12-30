// 一条收藏的小头像（报告的来源、助手改过的那几页）：作者的照片；自己放进来的、本机的文件没有作者，放来源的图标。
import type { Item } from '../../bridge';
import { Avatar, type AvatarSize } from '../../parts';
import { sourceById } from '../../sources';

export function ItemFace({ item, size, className }: { item: Item; size: AvatarSize; className?: string }) {
  const site = sourceById(item.source);
  if (site?.local) return <Avatar className={className} src={null} name="" icon={site.icon} size={size} />;
  return <Avatar className={className} src={item.avatar} name={item.authorName} seed={item.authorHandle} size={size} />;
}

/** 拿来认它的一张图 */
export const thumbOf = (item: Item): string | null =>
  item.media.find((one) => one.thumb)?.thumb ?? item.note?.cover?.src ?? item.video?.cover?.src ?? null;
