// 一个 GitHub 项目在列表里要用的几样，从列表的一条里取：标题是项目名，摘要是那句话（没有中文介绍时是 GitHub 上的原简介），
// 版块是主要语言，点赞数是星数，配图是封面（后台只给存在本机的；没有的画星图）。
import type { Item } from '../../bridge';

export interface ProjectFacts {
  /** 在 GitHub 上的编号：星图照它画 */
  id: string;
  owner: string;
  name: string;
  /** 一句话说清是干什么的；没写是空的 */
  line: string;
  language: string | null;
  stars: number | null;
  cover: string | null;
}

export const projectFacts = (item: Item): ProjectFacts => ({
  id: item.sourceId ?? String(item.id),
  owner: item.authorHandle,
  name: item.lead,
  line: item.article?.summary ?? '',
  language: item.article?.where ?? null,
  stars: item.stats?.likes ?? null,
  cover: item.media[0]?.thumb ?? null,
});
