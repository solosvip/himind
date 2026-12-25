// 用大白话找（GitHub这条线第 11 张，照搬 HiGitHub 的 search）：把一句话拆成几个词，给每个项目打分，分成「对得上」和「沾一点边」两堆，
// 并记下是在哪里对上的（标黄、写「对上了哪里」）。全在窗口里算，不问后台、不花钱。

/** 在哪几样里找：名字、多要紧、「对上了哪里」那一行怎么叫它。名字和一句话墙上本来就写着，不另外叫 */
const FIELDS = [
  { key: 'name', weight: 10, label: '' },
  { key: 'line', weight: 9, label: '' },
  { key: 'tags', weight: 7, label: '标签' },
  { key: 'aliases', weight: 7, label: '别名' },
  { key: 'owner', weight: 5, label: '作者' },
  { key: 'category', weight: 5, label: '分类' },
  { key: 'language', weight: 5, label: '语言' },
  { key: 'abilities', weight: 4, label: '功能' },
  { key: 'scenes', weight: 4, label: '场景' },
  { key: 'usage', weight: 4, label: '使用方式' },
  { key: 'topics', weight: 4, label: 'GitHub 话题' },
  { key: 'description', weight: 4, label: 'GitHub 简介' },
  { key: 'about', weight: 3, label: '简介' },
] as const;

type FieldKey = (typeof FIELDS)[number]['key'];
/** 一个项目能找的字：列着好几条的（标签、功能、场景……）各是各的一条 */
export type Words = Record<FieldKey, readonly string[]>;

interface Indexed {
  id: number;
  words: Words;
  /** 小写、全角换半角以后的 */
  text: Record<FieldKey, string>;
  /** 名字只留字母数字和汉字：「ytdlp」对得上「yt-dlp」 */
  bare: string;
  all: string;
}

export interface Hit {
  strong: boolean;
  score: number;
  /** 对上的那几个词，长的在前（标黄） */
  pieces: string[];
  /** 墙上看不出来的，写明对上了哪里 */
  where: { label: string; text: string } | null;
}

export const plain = (text: string) =>
  text.toLowerCase().replace(/[！-～]/g, (one) => String.fromCharCode(one.charCodeAt(0) - 0xfee0)).replace(/　/g, ' ');
const bare = (text: string) => plain(text).replace(/[^a-z0-9一-鿿]/g, '');
const SEPARATOR = ' · ';

export function indexWords(id: number, words: Words): Indexed {
  const text = Object.fromEntries(FIELDS.map(({ key }) => [key, plain(words[key].join(SEPARATOR))])) as Indexed['text'];
  return { id, words, text, bare: bare(words.name.join('')), all: Object.values(text).join('\n') };
}

/** 句子里不带信息的词，先拿掉再比。只收两个字以上的：单个字容易误伤（「用」会伤到「用户」） */
const STOP = [
  ...['帮我把', '可以把', '用来把', '看到的', '看过的', '找一下', '有没有', '是不是', '的那个', '相关的', '之类的', '好用的'],
  ...['那个', '这个', '一个', '有个', '哪个', '那种', '这种', '一种', '那些', '这些', '一些', '什么', '怎么', '怎样', '可以', '能够', '能把'],
  ...['用来', '用于', '帮我', '帮忙', '好像', '来着', '之类', '类似', '之前', '以前', '曾经', '记得', '收藏', '收过', '收的', '收了', '点的', '点了'],
  ...['点过', '存的', '存了', '加的', '星标', '加星', '项目', '工具', '软件', '东西', '开源', '仓库', '那款', '这款', '一款', '某个', '叫做', '名字'],
  ...['忘了', '我想', '想找', '找找', '一下', '相关', '啥的', '比较', '变成', '转成', '转为', '做成', '弄成'],
];
const TAIL = new Set('的了吗呢吧啊呀嘛');
const HEAD = new Set('的了把给让将被');
const SPLIT = /[\s,，。、;；:：!！?？"'“”‘’()（）[\]【】<>《》/\\|~`]+/;
const RUNS = /[一-鿿]+|[a-z0-9][a-z0-9.+#_-]*/g;
const isChinese = (text: string) => /[一-鿿]/.test(text);

export interface Term {
  chinese: boolean;
  text: string;
}

function trimmed(text: string): string {
  let [start, end] = [0, text.length];
  while (end - start > 1 && HEAD.has(text[start]!)) start += 1;
  while (end - start > 1 && TAIL.has(text[end - 1]!)) end -= 1;
  return text.slice(start, end);
}

/** 一句话拆成要比的词 */
export function termsOf(said: string): Term[] {
  const terms: Term[] = [];
  for (const chunk of plain(said).split(SPLIT)) {
    for (const run of chunk.match(RUNS) ?? []) {
      if (!isChinese(run)) {
        const word = run.replace(/[._-]+$/, '');
        if (word) terms.push({ chinese: false, text: word });
        continue;
      }
      const rest = STOP.reduce((left, word) => left.split(word).join(' '), run);
      for (const piece of rest.split(' ')) {
        const clean = trimmed(piece);
        if (clean.length >= 2) terms.push({ chinese: true, text: clean });
      }
    }
  }
  if (terms.length) return terms;
  // 整句话只有一个字（「图」）时也能搜；虚字不算（「上个月的」拿掉时间以后只剩「的」）
  const only = plain(said).split(SPLIT).join('');
  return only.length === 1 && isChinese(only) && !TAIL.has(only) && !HEAD.has(only) ? [{ chinese: true, text: only }] : [];
}

interface Spot {
  key: FieldKey;
  label: string;
  index: number;
  weight: number;
}

/** 在一个项目里找一个词：对上的几样里最要紧的那一样 */
function bestSpot(one: Indexed, needle: string): Spot | null {
  let best: Spot | null = null;
  for (const { key, label, weight: base } of FIELDS) {
    const index = one.text[key].indexOf(needle);
    if (index < 0) continue;
    // 名字从头对上的、整个就是它的更要紧
    const head = key === 'name' && (index === 0 || !/[a-z0-9]/.test(one.text.name[index - 1]!));
    const weight = base + (head ? 3 : 0) + (key === 'name' && one.text.name === needle ? 6 : 0);
    if (!best || weight > best.weight) best = { key, label, index, weight };
  }
  return best;
}

/** 从左到右，每次取对得上的最长一段（至少两个字） */
function pieces(text: string, has: (part: string) => boolean): [start: number, length: number][] {
  const found: [number, number][] = [];
  for (let i = 0; i < text.length - 1; ) {
    let length = text.length - i;
    while (length >= 2 && !has(text.slice(i, i + length))) length -= 1;
    if (length >= 2) found.push([i, length]);
    i += Math.max(1, length >= 2 ? length : 1);
  }
  return found;
}

interface Match {
  /** 这个词对上了多少，0 到 1 */
  part: number;
  weight: number;
  spots: { piece: string; spot: Spot }[];
}
const NONE: Match = { part: 0, weight: 0, spots: [] };

function matchWord(one: Indexed, term: Term): Match {
  const spot = bestSpot(one, term.text);
  if (spot) return { part: 1, weight: spot.weight, spots: [{ piece: term.text, spot }] };
  const squeezed = bare(term.text);
  return squeezed.length >= 3 && one.bare.includes(squeezed) ? { part: 1, weight: 8, spots: [] } : NONE;
}

/** chars：这个词里每个字有多要紧；谁都对不上的字是 0，不参与评判 */
function matchChinese(one: Indexed, term: Term, chars: readonly number[]): Match {
  const whole = bestSpot(one, term.text);
  if (whole) return { part: 1, weight: whole.weight + 2, spots: [{ piece: term.text, spot: whole }] };
  if (term.text.length < 3) return NONE;
  const spans = pieces(term.text, (part) => one.all.includes(part));
  if (!spans.length) return NONE;
  const spots = spans.flatMap(([start, length]) => {
    const piece = term.text.slice(start, start + length), spot = bestSpot(one, piece);
    return spot ? [{ piece, spot }] : [];
  });
  const sum = (list: readonly number[]) => list.reduce((all, n) => all + n, 0);
  const gained = sum(spans.flatMap(([start, length]) => chars.slice(start, start + length)));
  const covered = sum(spots.map(({ piece }) => piece.length));
  const weight = covered ? sum(spots.map(({ piece, spot }) => spot.weight * piece.length)) / covered : 0;
  return { part: Math.min(1, gained / sum(chars)), weight, spots };
}

/** 对上的地方前后的一小段原文；列着好几条的取对上的那一条 */
function whereText(one: Indexed, piece: string, { key, index }: Spot): string {
  const listed = one.words[key];
  const found = listed.filter((part) => plain(part).includes(piece));
  if (key === 'tags' || key === 'aliases') return found.join(SEPARATOR) || listed.join(SEPARATOR);
  if (listed.length > 1 && found[0]) return found[0];
  const text = listed.join(SEPARATOR), start = Math.max(0, index - 12), end = Math.min(text.length, index + 60);
  return `${start > 0 ? '…' : ''}${text.slice(start, end)}${end < text.length ? '…' : ''}`; // 省略号例外：截断的长文
}

export type Finder = (said: string) => Map<number, Hit> | null;

/** 对着这些项目找；回 null 是这句话里没有能比的词（不照字筛） */
export function createFinder(list: readonly Indexed[]): Finder {
  const joined = (key: FieldKey) => list.map((one) => one.text[key]).join('\n');
  const everything = list.map((one) => one.all).join('\n');
  const byField = [...FIELDS].sort((a, b) => b.weight - a.weight).map(({ key, weight }) => ({ weight, text: joined(key) }));
  /** 一段字最显眼能出现在哪：只在长长的介绍里出现过的，不如名字、标签里有的要紧 */
  const importance = (piece: string) => byField.find(({ text }) => text.includes(piece))?.weight ?? 0;

  function charsOf(text: string): number[] {
    if (everything.includes(text)) return Array.from(text, () => 1);
    const chars = Array.from(text, () => 0);
    for (let i = 0; i < text.length - 1; i += 1) {
      for (let length = 2; length <= Math.min(8, text.length - i); length += 1) {
        const piece = text.slice(i, i + length);
        if (!everything.includes(piece)) break;
        const value = importance(piece);
        for (let k = i; k < i + length; k += 1) chars[k] = Math.max(chars[k]!, value);
      }
    }
    return chars;
  }

  return (said) => {
    const terms = termsOf(said);
    if (!terms.length) return null;
    const live = terms
      .map((term) => ({ term, chars: term.chinese ? charsOf(term.text) : [1] }))
      .filter(({ chars }) => chars.some((n) => n > 0));
    const hits = new Map<number, Hit>();
    if (!live.length) return hits;
    for (const one of list) {
      const matches = live.map(({ term, chars }) => (term.chinese ? matchChinese(one, term, chars) : matchWord(one, term)));
      const parts = matches.map(({ part }) => part);
      const strong = Math.min(...parts) >= 0.6;
      if (!strong && parts.reduce((all, n) => all + n, 0) / parts.length < 0.3) continue;
      const spots = matches.flatMap((match) => match.spots);
      const found = [...new Set(spots.map(({ piece }) => piece))].sort((a, b) => b.length - a.length);
      const seen = found.every((piece) => one.text.name.includes(piece) || one.text.line.includes(piece));
      const deepest = spots.filter(({ spot }) => spot.label).sort((a, b) => b.spot.weight - a.spot.weight)[0];
      hits.set(one.id, {
        strong,
        score: matches.reduce((all, { part, weight }) => all + part * weight, 0),
        pieces: found,
        where: deepest && !seen ? { label: deepest.spot.label, text: whereText(one, deepest.piece, deepest.spot) } : null,
      });
    }
    return hits;
  };
}
