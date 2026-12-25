// 输入框里贴的是不是一个 GitHub 项目的网址（规矩和后台的 GitHubLink 一样，少一条「GitHub 自己占着的名字」：认错了也只是说没收过）。
import type { Item } from '../../bridge';

export interface ProjectLink {
  owner: string;
  name: string;
  url: string;
}

const LINK = /^(?:https?:\/\/)?(?:www\.)?github\.com\/([a-z0-9][a-z0-9-]{0,38})\/([\w.-]{1,100}?)(?:\.git)?(?:[/?#].*)?$/i;

export function parseProjectLink(text: string): ProjectLink | null {
  const [, owner, name] = LINK.exec(text.trim()) ?? [];
  return owner && name ? { owner, name, url: `https://github.com/${owner}/${name}` } : null;
}

/** GitHub 的名字不分大小写 */
export const sameProject = (item: Item, { owner, name }: ProjectLink) =>
  item.authorHandle.toLowerCase() === owner.toLowerCase() && item.lead.toLowerCase() === name.toLowerCase();
