// 打的是一句话，还是几个词（规格「只留一个框」）：一句话回车交给助手，几个词照旧搜。认错了按 ⌘↩ 是另一种。
// 和 search 的 isSentence 不是一回事：那个管的是照意思搜还是照字搜，拆得更碎。

/** 句子里才有的标点；光有标点不算 */
const MARKS = /[？?，。！]/;
/** 问话、叫它做事才说的字。哪吒、把手这样的词不算 */
const SAYS = /怎么|什么|哪(?!吒)|为啥|吗|呢|是谁|多少|有没有|帮我|给我|把(?!手|戏|握|关|柄|脉)|一下|整理|归类|挪|改成|写一|写份|写成|找一|再.{1,4}一[点些]|这.{0,3}不对/;
const ENGLISH = /^(?:how|what|why|who|which|where|when|can|could|is|are|do|does|did|should|please)\s+\S+\s+\S/i;
/** 汉字、词有这么多就是一句话 */
const LONG = 9, WORDS = 5;

export function isAsk(q: string): boolean {
  const said = q.trim(), han = said.match(/\p{Script=Han}/gu)?.length ?? 0, words = said.split(/\s+/).filter((one) => /[\p{L}\p{N}]/u.test(one)).length;
  if (!words) return false;
  if (han >= LONG || words >= WORDS || MARKS.test(said) || ENGLISH.test(said)) return true;
  // 光是「整理」「多少」两个字，是在搜这个词
  return han > 2 && SAYS.test(said);
}
