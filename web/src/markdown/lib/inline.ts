// 一行里的写法（照新原型 MD排版.js，Obsidian 的写法）：加粗、斜体、删除线、==高亮==、行内代码、<br>；[文字](网址)、直接写的网址、
// [[双链]]、[[#某一节]]；图片（网上的、笔记文件夹里的）；\* 转义；%% 注释 %% 不显示；行尾的 ^块编号 不显示。
// 从左往右认，排在前面的先认；认出来的是一棵小树（Inline），排成元素的事交给 MarkdownBody。

/** 链接指向哪：网址（用浏览器打开）、这一篇里的一节、收过的别的笔记（按文件名找） */
export type LinkTarget = { kind: 'url'; url: string } | { kind: 'section'; name: string } | { kind: 'note'; name: string };

/** 直接写的网址：到空格、括号、中日韩文字、全角标点为止，末尾的句号逗号不算（知识库的正文也认它） */
export const BARE_URL = /https?:\/\/[^\s<>()[\]{}"'`⺀-鿿가-힯＀-￯]*[^\s<>()[\]{}"'`⺀-鿿가-힯＀-￯.,:;!?*_~]/;

export type Inline =
  | { k: 'text'; text: string }
  | { k: 'code'; text: string }
  | { k: 'br' }
  | { k: 'b' | 'i' | 's' | 'mark'; kids: Inline[] }
  /** wiki：写成 [[ ]] 的（样子是双链） */
  | { k: 'link'; to: LinkTarget; wiki: boolean; kids: Inline[] }
  /** width：![说明|300](网址) 这样定了宽的 */
  | { k: 'img'; src: string; alt: string; width: number | null }
  /** 笔记文件夹里的图：拖进来的只有这一个文件，图没跟着来 */
  | { k: 'missing'; name: string };

const IMG = /\.(png|jpe?g|gif|webp|svg|bmp|avif|heic)$/i;
const decode = (s: string) => {
  try {
    return decodeURIComponent(s);
  } catch {
    return s;
  }
};

/** [[笔记名#某一节|显示成]]：有别名显示别名；没有时写「笔记名 > 某一节」（和 Obsidian 一样）；只写 #某一节 的是这一篇里的一节 */
export function wikiParts(raw: string): { name: string; sec: string; label: string } {
  const [target = '', ...alias] = raw.split('|');
  const [name = '', ...sec] = target.split('#');
  const n = name.trim();
  const s = sec.join('#').trim();
  const al = alias.join('|').trim();
  return { name: n, sec: s, label: al || (n && s && !s.startsWith('^') ? `${n} > ${s}` : n || s.replace(/^\^/, '')) };
}

const text = (s: string): Inline => ({ k: 'text', text: s });

function linkTo(href: string, kids: Inline[]): Inline[] {
  const to = href.replace(/^<|>$/g, '').trim();
  if (!to) return kids;
  if (to.startsWith('#')) return [{ k: 'link', to: { kind: 'section', name: decode(to.slice(1)) }, wiki: false, kids }];
  if (/^[a-z][\w+.-]*:/i.test(to)) return [{ k: 'link', to: { kind: 'url', url: to }, wiki: false, kids }];
  // 写成相对路径的，指的是笔记文件夹里别的笔记
  const name = decode(to.split(/[?#]/)[0] ?? '').replace(/\.md$/i, '');
  return [{ k: 'link', to: { kind: 'note', name }, wiki: true, kids }];
}

function wiki(raw: string): Inline[] {
  const w = wikiParts(raw);
  const label = [text(w.label)];
  if (!w.name) return [{ k: 'link', to: { kind: 'section', name: w.sec }, wiki: true, kids: label }];
  return [{ k: 'link', to: { kind: 'note', name: w.name }, wiki: true, kids: label }];
}

/** ![[图.png]] 写「未找到图片」；![[别的笔记]] 先当成双链 */
function embed(raw: string): Inline[] {
  const w = wikiParts(raw);
  const file = w.name.split('/').pop() ?? w.name;
  return IMG.test(file) ? [{ k: 'missing', name: file }] : wiki(raw);
}

function image(rawAlt: string, rawSrc: string): Inline[] {
  const src = rawSrc.replace(/^<|>$/g, '').trim();
  const size = rawAlt.match(/^(.*?)\|(\d+)(?:x\d+)?$/);
  const alt = size ? (size[1] ?? '') : rawAlt;
  const file = decode((src.split(/[?#]/)[0] ?? '').split('/').pop() ?? '');
  if (!/^((https?:)?\/\/|himind:\/\/files\/|data:image\/)/i.test(src)) return [{ k: 'missing', name: file }];
  return [{ k: 'img', src, alt, width: size ? Number(size[2]) : null }];
}

type Make = (m: RegExpExecArray) => Inline[];
/** 每条：长什么样、排成什么、只要字的时候（摘要、目录）是什么 */
const RULES: [RegExp, Make, (m: RegExpExecArray) => string][] = [
  [/\\([!-/:-@[-`{-~])/y, (m) => [text(m[1]!)], (m) => m[1]!],
  [/%%[\s\S]*?%%/y, () => [], () => ''],
  [/`([^`]+)`/y, (m) => [{ k: 'code', text: m[1]! }], (m) => m[1]!],
  [/<br\s*\/?>/iy, () => [{ k: 'br' }], () => ' '],
  [/!\[\[([^[\]]+)\]\]/y, (m) => embed(m[1]!), () => ''],
  [/!\[((?:[^[\]]|\[[^[\]]*\])*)\]\(\s*(<[^>]*>|(?:[^()\s]|\([^()\s]*\))*)(?:\s+"[^"]*")?\s*\)/y, (m) => image(m[1]!, m[2]!), () => ''],
  [/\[\[([^[\]]+)\]\]/y, (m) => wiki(m[1]!), (m) => wikiParts(m[1]!).label],
  [/\[((?:[^[\]]|\[[^[\]]*\])+)\]\(\s*(<[^>]*>|(?:[^()\s]|\([^()\s]*\))*)(?:\s+"[^"]*")?\s*\)/y, (m) => linkTo(m[2]!, inline(m[1]!)), (m) => plain(m[1]!)],
  [/<((?:https?|mailto):[^>\s]+)>/y, (m) => linkTo(m[1]!, [text(m[1]!)]), (m) => m[1]!],
  [
    new RegExp(BARE_URL.source, 'y'),
    (m) => linkTo(m[0], [text(m[0])]),
    (m) => m[0],
  ],
  [/\*\*\*(?=[^\s*])([\s\S]*?[^\s*])\*\*\*(?!\*)/y, (m) => [{ k: 'b', kids: [{ k: 'i', kids: inline(m[1]!) }] }], (m) => plain(m[1]!)],
  [/\*\*(?=[^\s*])([\s\S]*?[^\s*])\*\*(?!\*)/y, (m) => [{ k: 'b', kids: inline(m[1]!) }], (m) => plain(m[1]!)],
  [/__(?=[^\s_])([\s\S]*?[^\s_])__(?![\p{L}\p{N}_])/uy, (m) => [{ k: 'b', kids: inline(m[1]!) }], (m) => plain(m[1]!)],
  [/~~(?=[^\s~])([\s\S]*?[^\s~])~~(?!~)/y, (m) => [{ k: 's', kids: inline(m[1]!) }], (m) => plain(m[1]!)],
  [/==(?=[^\s=])([\s\S]*?[^\s=])==(?!=)/y, (m) => [{ k: 'mark', kids: inline(m[1]!) }], (m) => plain(m[1]!)],
  [/\*(?=[^\s*])([\s\S]*?[^\s*])\*(?!\*)/y, (m) => [{ k: 'i', kids: inline(m[1]!) }], (m) => plain(m[1]!)],
  [/_(?=[^\s_])([\s\S]*?[^\s_])_(?![\p{L}\p{N}_])/uy, (m) => [{ k: 'i', kids: inline(m[1]!) }], (m) => plain(m[1]!)],
];
const STARTS = '\\%`<![h*_~=';

function scan<T>(raw: string, make: (m: RegExpExecArray, rule: (typeof RULES)[number]) => T[], word: (s: string) => T): T[] {
  // 行尾的 ^块编号（Obsidian 引用一段话用的）不显示
  const s = raw.replace(/\s\^[\w-]+\s*$/, '');
  const out: T[] = [];
  let buf = '';
  for (let i = 0; i < s.length; ) {
    let hit: { m: RegExpExecArray; rule: (typeof RULES)[number] } | null = null;
    // 词中间的 _（file_name 这样的）不算斜体
    if (STARTS.includes(s[i]!) && !(s[i] === '_' && /[\p{L}\p{N}]/u.test(s[i - 1] ?? ''))) {
      for (const rule of RULES) {
        rule[0].lastIndex = i;
        const m = rule[0].exec(s);
        if (m) {
          hit = { m, rule };
          break;
        }
      }
    }
    if (!hit) {
      buf += s[i++];
      continue;
    }
    if (buf) out.push(word(buf));
    buf = '';
    out.push(...make(hit.m, hit.rule));
    i += hit.m[0].length;
  }
  if (buf) out.push(word(buf));
  return out;
}

/** 一行排成小树 */
export function inline(s: string): Inline[] {
  return scan(s, (m, rule) => rule[1](m), text);
}

/** 一行只要字（摘要、目录、标题）：去掉写法的记号 */
export function plain(s: string): string {
  return scan(
    s,
    (m, rule) => [rule[2](m)],
    (w) => w,
  ).join('');
}
