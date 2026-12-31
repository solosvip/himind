// 名单里一份报告最下面那行小字：哪天写的、用了几条，没写完的说一声。
import type { ReportSummary } from '../../bridge';
import { dateText } from '../../shared';

export const factsOf = ({ beganAt, used, state }: ReportSummary, now: Date): string =>
  [dateText(beganAt, now), used > 0 && `用了 ${used} 条`, state === 'stopped' && '写到一半停下了', state === 'failed' && '未写完'].filter(Boolean).join(' · ');
