// 底下那个搜索框，对着正文的中线（at）；离窗口两边至少留一点。
import { AskBox, type AskBoxProps } from '../../knowledge-tree';

const ASK = { half: 170, height: 44, fromBottom: 66 };
const EDGE = 12;

interface PageAskProps extends Pick<AskBoxProps, 'draft' | 'onLeave'> {
  size: { width: number; height: number } | null;
  at: number | null;
}

export function PageAsk({ size, at, ...rest }: PageAskProps) {
  if (!size || at === null) return null;
  const cx = Math.max(ASK.half + EDGE, Math.min(at, size.width - ASK.half - EDGE));
  return <AskBox cx={cx} stone={{ half: ASK.half, height: ASK.height, top: size.height - ASK.fromBottom }} hint="在知识库中搜索" {...rest} />;
}
