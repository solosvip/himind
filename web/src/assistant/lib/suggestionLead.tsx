// 一个条件左边画什么：作者是头像，别的是图标。
import { categoryIcon } from '../../categories';
import type { IconName } from '../../icons';
import { Avatar } from '../../parts';
import type { Suggestion } from '../../search';
import { sourceById } from '../../sources';

export const suggestionFace = (one: Suggestion) =>
  one.kind === 'author' ? <Avatar src={one.author.avatar} name={one.author.name} seed={one.author.handle} size="xs" /> : undefined;

export function suggestionIcon(one: Suggestion): IconName {
  if (one.kind === 'category') return categoryIcon(one.category);
  if (one.kind === 'source') return sourceById(one.source.id)?.icon ?? 'search';
  return one.kind === 'time' ? 'clock' : 'people';
}
