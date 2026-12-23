// 窗口照现在的纸画成什么样：铺在 .win 上的那一层（--paper-layer），和纸透不透出玻璃（.win 的 data-paper-see，
// DESIGN.md 令牌区「纸透出玻璃」那一组照它换：纸上的次要小字加深一档、吸顶的条把底下滚过去的字糊掉）
import { alphaOf, paperById, paperLayer, seesThrough } from './papers';
import { usePaperState } from './paperStore';

export function usePaperLook(): { layer: string; seeThrough: boolean } {
  const { paper: id, alphas } = usePaperState();
  const paper = paperById(id);
  const alpha = alphaOf(paper, alphas);
  return { layer: paperLayer(paper, alpha), seeThrough: seesThrough(alpha) };
}
