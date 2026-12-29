// 图片那面墙：怎么拼在 pictureRows，一格是一张图（PictureCell），点开在那一排下面展开（Unfold）。
import { useCallback } from 'react';
import { PictureBundle } from './bundleCells';
import { Coming } from './Coming';
import type { Entry } from './entries';
import { KindWall, type KindWallProps } from './KindWall';
import { PictureCell } from './PictureCell';
import { pictureRows, shotsOf, wallRatio } from './pictureRows';
import { px } from './sizes';
import { Unfold } from './Unfold';

const FRESH = { width: 4, height: 3 };
const ratioOf = ({ prompt, coming }: Entry) => wallRatio((prompt ? shotsOf(prompt)[0] : coming?.cover) ?? FRESH);
const isPaper = ({ prompt }: Entry) => !!prompt && !shotsOf(prompt).length;

export function PictureWall(props: KindWallProps) {
  const { width, tier } = props, gap = px('--prompt-gap');
  const arrange = useCallback((some: readonly Entry[]) => pictureRows(some.map(ratioOf), width, tier, gap, some.map(isPaper)), [width, tier, gap]);
  return (
    <KindWall {...props} label="图片提示词" gap={gap} arrange={arrange} flight={{ round: [0, px('--r-float')], lead: 0.5 }}
      renderCell={(cell) => <PictureCell {...cell} />} renderBundle={(cell) => <PictureBundle {...cell} />} renderComing={(one) => <Coming one={one} />}
      renderPanel={(panel) => <Unfold {...panel} />} />
  );
}
