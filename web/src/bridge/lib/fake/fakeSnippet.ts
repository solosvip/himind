// 假外框照后台的 ItemSearch.snippet 算「搜到的那句」（待定第 44 张）：要搜的字里第一处有词的那一行，作者名字、@账号那两行不算；
// 词前面留 16 个字，一共最多 120 个字，两头截了的写「…」；英文不分大小写。假数据要搜的字是正文加上检查放进去的 search_text（假的推文串、长文正文）。
const BEFORE = 16;
const LENGTH = 120;

const asciiLower = (text: string) => text.replace(/[A-Z]/g, (char) => char.toLowerCase());

export function fakeSnippet(body: string, words: readonly string[], skipping: ReadonlySet<string>): string | undefined {
  const wanted = words.map((word) => [...asciiLower(word)]).filter((word) => word.length > 0);
  if (!wanted.length) return undefined;
  for (const raw of body.split('\n')) {
    const line = raw.trim();
    if (!line || skipping.has(line)) continue;
    const chars = [...line];
    const lower = [...asciiLower(line)];
    const found = wanted.map((word) => firstIndex(word, lower)).filter((at) => at >= 0);
    if (!found.length) continue;
    const hit = Math.min(...found);
    const start = hit > BEFORE ? hit - BEFORE : 0;
    const end = Math.min(chars.length, start + LENGTH);
    return (start > 0 ? '…' : '') + chars.slice(start, end).join('') + (end < chars.length ? '…' : '');
  }
  return undefined;
}

function firstIndex(needle: readonly string[], hay: readonly string[]): number {
  for (let start = 0; start + needle.length <= hay.length; start++) {
    if (needle.every((char, n) => hay[start + n] === char)) return start;
  }
  return -1;
}
