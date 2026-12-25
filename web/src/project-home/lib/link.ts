// 输入框里贴的是不是网址（照搬 HiGitHub 的 link）：GitHub 的项目认出是哪个，后面跟着的中文说明不算进去；
// 别人的主页、别的网站也认出来，好说清收不了什么。认项目的规矩和后台的 GitHubLink 一样，只是议题、代码文件这些页也认得出是哪个项目。
import type { Item } from '../../bridge';

export interface ProjectLink {
  owner: string;
  name: string;
  url: string;
}

export interface Address {
  /** 指着哪个 GitHub 项目；不是项目的是 null */
  project: ProjectLink | null;
  /** 贴的是谁的 GitHub 主页 */
  account: string | null;
}

/** GitHub 自己占着的第一段：不是人，也不是组织（和后台 GitHubLink 的名单一样） */
const RESERVED = new Set(
  [
    'about apps codespaces collections customer-stories dashboard enterprise events explore features gist issues login marketplace new',
    'notifications organizations orgs pricing pulls search sessions settings signup sponsors stars topics trending users',
  ].flatMap((line) => line.split(' ')),
);

/** 网址里能出现的字符：后面跟着的中文标点和说明不算 */
const CHARS = "[A-Za-z0-9\\-._~:/?#\\[\\]@!$&'()*+,;=%]";
/** 不带 https 的也认，只认常见的后缀：「node.js/…」这种还是当词找 */
const ADDRESS = new RegExp(`https?://${CHARS}+|(?<![\\w./@-])(?:[a-z0-9-]+\\.)+(?:com|org|net|io|cn|dev|app|co|cc)/${CHARS}*`, 'i');
const SSH = /git@github\.com:([^/\s]+)\/([^/\s]+)/i;

/** 不是网址的是 null：照常找 */
export function parseAddress(text: string): Address | null {
  const [, sshOwner, sshName] = SSH.exec(text) ?? [];
  if (sshOwner && sshName) return { project: projectAt(sshOwner, sshName), account: null };
  const found = ADDRESS.exec(text)?.[0].replace(/[.,;:!?)\]'"]+$/, '');
  if (!found) return null;
  const url = URL.parse(/^https?:/i.test(found) ? found : `https://${found}`);
  // 「https://」后面还没打完
  if (!url?.hostname.includes('.')) return null;
  if (!/^(www\.)?github\.com$/.test(url.hostname)) return { project: null, account: null };
  const [owner, name] = url.pathname.split('/').filter(Boolean);
  const account = owner && !name && !RESERVED.has(owner.toLowerCase()) ? owner : null;
  return { project: owner && name ? projectAt(owner, name) : null, account };
}

function projectAt(owner: string, raw: string): ProjectLink | null {
  const name = raw.replace(/\.git$/i, '');
  if (RESERVED.has(owner.toLowerCase()) || !/^[a-z0-9][a-z0-9-]{0,38}$/i.test(owner) || !/^[\w.-]{1,100}$/.test(name) || /^\.+$/.test(name)) return null;
  return { owner, name, url: `https://github.com/${owner}/${name}` };
}

/** GitHub 的名字不分大小写 */
export const sameProject = (item: Item, { owner, name }: ProjectLink) =>
  item.authorHandle.toLowerCase() === owner.toLowerCase() && item.lead.toLowerCase() === name.toLowerCase();
