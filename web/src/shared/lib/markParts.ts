// 搜索时把命中的词标出来（第 18 张工单，新原型 推特.js 的 mark）：一段字拆成几段，命中的那几段 hit 是 true，拿去包 <mark>。
// 几个词都标；英文只不分 A–Z 的大小写（和后台搜的时候一样，ItemSearch.asciiLower），别的字照原样比；重叠的从先出现的、长的那个算。
export interface MarkPart {
  text: string;
  hit: boolean;
}

const asciiLower = (text: string) => text.replace(/[A-Z]/g, (letter) => letter.toLowerCase());

export function markParts(text: string, words: readonly string[]): MarkPart[] {
  const wanted = [...new Set(words.map(asciiLower).filter(Boolean))].sort((a, b) => b.length - a.length);
  if (!wanted.length || !text) return text ? [{ text, hit: false }] : [];
  const lower = asciiLower(text);
  const parts: MarkPart[] = [];
  let at = 0;
  while (at < text.length) {
    let found = -1;
    let length = 0;
    for (const word of wanted) {
      const index = lower.indexOf(word, at);
      if (index >= 0 && (found < 0 || index < found)) {
        found = index;
        length = word.length;
      }
    }
    if (found < 0) break;
    if (found > at) parts.push({ text: text.slice(at, found), hit: false });
    parts.push({ text: text.slice(found, found + length), hit: true });
    at = found + length;
  }
  if (at < text.length) parts.push({ text: text.slice(at), hit: false });
  return parts;
}
