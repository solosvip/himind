// 一个网址是哪个平台的：画谁的图标、写谁的名字（选题发出去的那一篇）。名单里没有的写网站的域名。
import type { IconName } from '../../icons';
import { sourceById } from './sourceList';

/** 平台的域名，下级域名也算（www、mp、m……）；短链接的一起认 */
const HOSTS: Record<string, readonly string[]> = {
  x: ['x.com', 'twitter.com'],
  reddit: ['reddit.com', 'redd.it'],
  ins: ['instagram.com'],
  youtube: ['youtube.com', 'youtu.be'],
  github: ['github.com'],
  wechat: ['mp.weixin.qq.com'],
  xhs: ['xiaohongshu.com', 'xhslink.com'],
  douyin: ['douyin.com', 'iesdouyin.com'],
  bili: ['bilibili.com', 'b23.tv'],
};

export function linkSite(url: string): { icon: IconName; name: string } {
  let host: string;
  try {
    host = new URL(url).hostname.toLowerCase();
  } catch {
    return { icon: 'globe', name: url };
  }
  const id = Object.keys(HOSTS).find((one) => HOSTS[one]!.some((known) => host === known || host.endsWith(`.${known}`)));
  const source = id && sourceById(id);
  return source ? { icon: source.icon, name: source.name } : { icon: 'globe', name: host.replace(/^www\./, '') };
}
