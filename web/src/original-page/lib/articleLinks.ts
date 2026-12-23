// 从网页转来的正文（公众号、普通网页）里的链接点了怎么办：网址交给浏览器，页内的滑过去；里面没有双链。
import type { Shell } from '../../bridge';
import type { MarkdownLinks } from '../../markdown';
import { showToast } from '../../parts';
import { jumpToSection } from '../../toc';

export function articleLinks(shell: Shell): MarkdownLinks {
  return {
    url: (url) => shell.openLink(url),
    noteFound: () => false,
    note: () => {},
    section: (id) => id && jumpToSection(id),
    copy: (code) => {
      shell.copyText(code);
      showToast('已复制', { icon: 'copy' });
    },
  };
}
