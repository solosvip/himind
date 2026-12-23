// 收拖进来的文件时说的话（电脑上的文件第 01 张）：照现在能收哪几种来写（后台的登记表），接上新的一种话自己跟着变。
import type { AddSummary, LocalKind } from '../../bridge';

/** 中文里挨着英文、数字要空一格 */
const latin = (text: string) => /[A-Za-z0-9]/.test(text);
const space = (left: string, right: string) => (latin(left.slice(-1)) || latin(right.slice(0, 1)) ? ' ' : '');

/** 「视频」「视频和图片」「视频、PDF 和 MD」 */
export function joinNames(names: readonly string[]): string {
  if (names.length < 2) return names[0] ?? '';
  const head = names.slice(0, -1).join('、');
  const last = names[names.length - 1]!;
  return `${head}${latin(head.slice(-1)) ? ' ' : ''}和${latin(last.slice(0, 1)) ? ' ' : ''}${last}`;
}

/** 蒙层上那一行：哪几种放到哪一栏，「视频将添加到「视频」，PDF 和 MD 将添加到「文件」」 */
export function veilNote(kinds: readonly LocalKind[]): string {
  const labels = [...new Set(kinds.map((kind) => kind.label))];
  return labels
    .map((label) => {
      const names = joinNames(kinds.filter((kind) => kind.label === label).map((kind) => kind.name));
      return `${names}${latin(names.slice(-1)) ? ' ' : ''}将添加到「${label}」`;
    })
    .join('，');
}

/** 收不了的那几个怎么说：一个写名字，几个写「等 N 个」 */
export function refusedText(names: readonly string[], accepts: readonly string[]): string | null {
  if (!names.length) return null;
  const only = joinNames(accepts);
  return `「${names[0]}」${names.length > 1 ? `等 ${names.length} 个` : ''}无法添加：仅支持${space('持', only)}${only}`;
}

/** 这一批收完说什么：收进来的、之前添加过的、取消了的合成一句；没成的、收不了的各一句，要单独说的（老的 .doc）照后台那句说 */
export function addedText({ added, existed, failed, unsupported, hints, cancelled, accepts }: AddSummary) {
  const done =
    added.length && existed.length
      ? `已添加 ${added.length} 个文件，另有 ${existed.length} 个此前已添加`
      : added.length
        ? added.length > 1
          ? `已添加 ${added.length} 个文件`
          : `已添加「${added[0]!.name}」`
        : existed.length > 1
          ? `这 ${existed.length} 个文件此前均已添加`
          : existed.length
            ? `「${existed[0]!.name}」此前已添加`
            : null;
  const [first] = failed;
  return {
    done: cancelled ? (done ? `已取消添加；${done}` : '已取消添加') : done,
    failed: first ? `「${first.name}」${failed.length > 1 ? `等 ${failed.length} 个` : ''}添加失败：${first.reason}` : null,
    refused: refusedText(unsupported, accepts),
    hints,
  };
}
