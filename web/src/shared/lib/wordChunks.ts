// 大标题按词折行：把一句话切成几块，折行只落在块和块之间——一个词不拆到两行，数字跟着后面的量词走，标点不落到行首。
// 分词用浏览器自带的 Intl.Segmenter（不带词典）。它常把一个词切成单个的字（手|冲、链|条），单字照下面几条并回去。
// 各块接起来和原来的话一字不差；同一句算过就记着。

import { amounts, MEASURES } from './amounts';

const HAN = /^\p{Script=Han}+$/u;
const SPACE = /^\s+$/;
/** 不能落在行首的：收尾的标点 */
const CLOSING = /^[，。！？；：、）】」』》〉”’…·,.!?;:)\]}%]+$/;
/** 不能落在行尾的：开头的标点 */
const OPENING = /^[（【「『《〈“‘([{]+$/;
/** 跟在前面走的虚字 */
const AFTER = new Set('的了着过地得吗呢吧啊嘛么们');
/** 单着的时候跟后面走的字：副词、介词、连词、常见的单字动词 */
const BEFORE = new Set('不很更最太再也都就只才又还把被让给和与及或在从向对跟用看陪学做写读买找选装会能要想该可先别每这那哪一几第当');
const UNITS = new Set(MEASURES);
/** 以空白、句读收尾：后面的字不再往这一块上并 */
const STOPPED = /[\s，。！？；：、]$/;
const NUMBER = /(?:\d[\d.,:]*|[一二三四五六七八九十百千万两几半]+|[每多数])\s?$/;
/** 单字并起来最多这么长 */
const LONGEST = 6;

type Segmenting = { segment(text: string): Iterable<{ segment: string }> };
const segmenter: Segmenting | null = typeof Intl.Segmenter === 'function' ? new Intl.Segmenter('zh', { granularity: 'word' }) : null;

const kept = new Map<string, readonly string[]>();

interface Block {
  text: string;
  /** 只有一个汉字、还没找到伴 */
  lone: boolean;
}

export function wordChunks(text: string): readonly string[] {
  const known = kept.get(text);
  if (known) return known;
  const words = segmenter ? [...segmenter.segment(text)].map((one) => one.segment) : [text];
  const made = keepAmounts(text, settle(glue(words)));
  if (kept.size > 4000) kept.clear();
  kept.set(text, made);
  return made;
}

/** 第一遍：空白、标点、数字和量词、带连字符的英文、连着的两个单字 */
function glue(words: readonly string[]): Block[] {
  const out: Block[] = [];
  let open = '';
  for (let i = 0; i < words.length; i++) {
    const word = words[i]!;
    const last = out.at(-1);
    if (OPENING.test(word)) {
      open += word;
      continue;
    }
    if (last && !open && (SPACE.test(word) || CLOSING.test(word))) {
      // 1:15、3.5 这样数字当中的点和冒号：后面的数字一起并进来
      // 空白和收尾标点跟着走，单着的字还是单着
      const number = /^[.,:]$/.test(word) && /\d$/.test(last.text) && /^\d/.test(words[i + 1] ?? '');
      last.text += number ? word + words[++i]! : word;
      continue;
    }
    if (last && !open && (word === '-' || word === '/') && !SPACE.test(last.text.slice(-1))) {
      last.text += word + (words[++i] ?? '');
      last.lone = false;
      continue;
    }
    const counted = last && !open && NUMBER.test(last.text) && UNITS.has(word[0]!);
    const single = HAN.test(word) && word.length === 1 && !AFTER.has(word) && !BEFORE.has(word);
    const paired = last && !open && last.lone && !STOPPED.test(last.text) && single;
    if (counted || paired) {
      last.text += word;
      last.lone = false;
      continue;
    }
    out.push({ text: open + word, lone: !open && word.length === 1 && HAN.test(word) });
    open = '';
  }
  if (open) out.push({ text: open, lone: false });
  return out;
}

/** 第二遍：还单着的那个字，虚字跟前面，副词、介词跟后面，别的（多半是词尾：笔记|本）跟前面 */
function settle(blocks: readonly Block[]): string[] {
  const out: string[] = [];
  let lead = '';
  for (const [i, block] of blocks.entries()) {
    const text = lead + block.text;
    lead = '';
    const before = out.at(-1);
    if (!block.lone) {
      out.push(text);
      continue;
    }
    const word = block.text[0]!;
    const closed = STOPPED.test(block.text);
    const open = before !== undefined && !/[\s，。！？；：、）」』》”]$/.test(before) && before.length + text.length <= LONGEST;
    if (AFTER.has(word) && before !== undefined) out[out.length - 1] += text;
    else if (BEFORE.has(word) && !closed && i + 1 < blocks.length) lead = text;
    else if (open) out[out.length - 1] += text;
    else if (!closed && i + 1 < blocks.length) lead = text;
    else out.push(text);
  }
  return out;
}

/** 第三遍：切在一个数和它的单位中间的（「2 | GB」「6 | ～7」），并回一块 */
function keepAmounts(text: string, chunks: readonly string[]): string[] {
  const inside = new Set<number>();
  let at = 0;
  for (const one of amounts(text)) {
    if (one.whole) for (let i = 1; i < one.text.length; i++) inside.add(at + i);
    at += one.text.length;
  }
  const out: string[] = [];
  at = 0;
  for (const chunk of chunks) {
    if (inside.has(at)) out[out.length - 1] += chunk;
    else out.push(chunk);
    at += chunk.length;
  }
  return out;
}
