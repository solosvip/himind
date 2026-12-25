// 向后台要时间轴的一段段（后台的 /v1/items/counts，按存的时间数；作者页按发布时间数）：先问最早、最新那条什么时候，再照它定分界问每段几条。
import type { Binned, Filter, SearchFilter, Shell } from '../../bridge';
import { railEdges, segmentsFrom, type Segment } from './segments';

/** 列表只要哪些，轴就只数哪些：只要未读、标星的（filter），一个分类里的（category），一个作者的（author，后台按发布时间数），废纸篓里的（trash），
 *  搜到的（search，按保存时间数） */
export interface RailScope {
  filter?: Filter;
  /** 'none' 是尚未归类（待定第 31 张） */
  category?: number | 'none';
  author?: string;
  trash?: Binned;
  search?: SearchFilter;
}

/** 一条都没有是 []；没要到是 null */
export async function loadSegments(shell: Shell, source: string, now: Date, scope: RailScope = {}): Promise<Segment[] | null> {
  const { filter, category, author, trash, search } = scope;
  const span = await shell.counts({ source, filter, category, author, trash, search, edges: [] });
  if (!span.ok) return null;
  const { newest, oldest } = span.value;
  if (!newest || !oldest) return [];
  const edges = railEdges(oldest, newest, now);
  const counted = await shell.counts({ source, filter, category, author, trash, search, edges });
  if (!counted.ok) return null;
  return segmentsFrom(edges, counted.value.counts, now);
}
