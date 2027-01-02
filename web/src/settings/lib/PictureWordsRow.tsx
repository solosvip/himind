// 「自动归类」下面的一行（图片文字第 01 张）：以前同意发给它的那句里没有图片中的文字，归类时先不看，点「允许」再同意一回才看。同意过的没有这一行。
import { useState } from 'react';
import type { AIModels, WindowShell } from '../../bridge';
import { askConfirm, Button, showToast } from '../../parts';
import { recipientOf, wordsAgreement } from './decision';
import { Row } from './Group';

const NAME = '参考图片文字';

export function PictureWordsRow({ shell, ai, off, onAgreed }: { shell: WindowShell; ai: AIModels; off: boolean; onAgreed(now: AIModels): void }) {
  const [busy, setBusy] = useState(false), id = ai.toAgreeWords;
  if (id === null) return null;
  const allow = async () => {
    if (!(await askConfirm(wordsAgreement(ai, id)))) return;
    setBusy(true);
    // 照现在选的再选一回，只多带一个「同意了」
    const result = await shell.ai.use('quickDecide', id, { agree: true, toolModel: ai.toolModels.quickDecide, effort: ai.efforts.quickDecide });
    setBusy(false);
    if (result.ok) onAgreed(result.value);
    else showToast(result.reason === 'offline' ? '无法连接后台，未能修改' : `修改失败：${result.message}`, { icon: 'alert' });
  };
  return (
    <Row label={NAME} desc={`尚未允许将图片中的文字发送给「${recipientOf(ai, id)}」，归类时不参考`} data-row={NAME}>
      <Button size="sm" busy={busy} disabled={off} onClick={() => void allow()}>
        允许
      </Button>
    </Row>
  );
}
