// 一句原话拆成页上看得见的几行。原话是照后台整理过的原文记的（KnowledgeText.swift）：行首留着标题、列表、引用的记号，
// 图写成〔图 1〕，网址挪到行末的〔链接：…〕里；详情里没有这些字，拿去找以前先去掉。

const HEAD = /^(?:>\s*)*(?:#{1,6}\s+|[-*+]\s+(?:\[[ xX]\]\s+)?|\d{1,3}[.)]\s+)?/;

export function quoteLines(quote: string): string[] {
  return quote
    .split(/\n+|〔[^〕\n]*〕|\|/)
    .map((line) => line.trim())
    .filter((line) => !line.startsWith('```'))
    .map((line) => line.replace(HEAD, '').trim())
    .filter((line) => /[\p{L}\p{N}]/u.test(line));
}
