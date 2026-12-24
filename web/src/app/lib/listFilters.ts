// 列表工具栏右边的筛选：全部、未读、星标。
// 「未读」后面写这一页有几条未读（useUnreadCount，待定第 39 张）：没有未读、还没数好不写。
import type { SegmentedOption } from '../../parts';

const FILTERS = [
  { value: 'all', label: '全部' },
  { value: 'unread', label: '未读' },
  { value: 'starred', label: '星标' },
] as const;
export type FilterChoice = (typeof FILTERS)[number]['value'];

export function filterOptions(unread: number | null): SegmentedOption<FilterChoice>[] {
  return FILTERS.map((one) => (one.value === 'unread' && unread ? { ...one, count: unread } : one));
}
