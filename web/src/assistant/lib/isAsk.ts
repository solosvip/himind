// 打的是一句话，还是几个词（规格「只留一个框」）：一句话回车交给助手，几个词照旧搜。认错了按 ⌘↩ 是另一种。
// 和 search 的 isSentence 不是一回事：那个管的是照意思搜还是照字搜，拆得更碎。

/** 叫它动收藏、动分类的。标星的、防撤回这样的词不算 */
const DOES = /标星(?!的)|(?:放|挪|移|归|加)(?:进|到|出|好)|拿出来|(?<!防)撤回(?!消息)|[撤删去]掉[这那刚]|并[进到]|合并.+[和跟成]|改名.*[叫成为]|改叫|新建.*[一两几个]/;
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
  return han > 2 && (SAYS.test(said) || DOES.test(said));
}
