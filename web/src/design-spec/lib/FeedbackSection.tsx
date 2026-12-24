// 提示条、确认框和弹出窗口：几种提示条（带「撤销」的、带两个按钮的、只有一句话的、一下出四条看最多叠三条）；彻底删除弹确认框；
// 两样都行、得选一个的弹选择框（媒体下载第 02 张：打开下载时补不补）；
// 要先说清楚再做的事从窗口顶上滑下一张弹出窗口（第 34 张工单：了解本地模型、存到知识库）。
// 点了提示条上的哪个、确认框选了哪个、弹出窗口按了哪个写在旁边，检查靠它看真的执行了
import { useState } from 'react';
import { askConfirm, Button, Disclosure, Facts, Sheet, showToast } from '../../parts';
import { Row, Section } from './Section';

export function FeedbackSection() {
  const [clicked, setClicked] = useState('还没点');
  const [answer, setAnswer] = useState('还没选');
  const [sheet, setSheet] = useState(false);
  const [sheetAnswer, setSheetAnswer] = useState('还没按');
  const shut = (what: string) => () => {
    setSheet(false);
    setSheetAnswer(what);
  };
  const did = (what: string) => () => setClicked(what);
  const ask = async () => {
    const yes = await askConfirm({ title: '彻底删除这条内容？', detail: '删除后无法恢复，也不能用 ⌘Z 撤销。' });
    setAnswer(yes ? '彻底删除' : '取消');
  };
  const choose = async () => {
    const yes = await askConfirm({
      title: '下载 X 以前未保存的图片和视频？',
      facts: [['图片', '3,230 张'], ['视频', '30 个'], ['大小', '约 969 MB'], ['预计用时', '约 3 小时']],
      detail: '为避免被网站限制，下载会分批慢速进行；也可以稍后在设置中开始。',
      confirmLabel: '开始下载', cancelLabel: '以后再说', tone: 'choice',
    });
    setAnswer(yes ? '开始下载' : '以后再说');
  };
  return (
    <Section id="feedback" title="提示条、确认框、弹出窗口" note="结果不在眼前的事，右下角出提示条：能撤销的带「撤销」，能去看的带「查看」；4 秒左右自己走，鼠标停在上面时不走，最多叠三条。只有做了回不去的弹确认框：↩ 删、Esc 取消，Tab 在两个按钮之间换；两样都行、得选一个的弹选择框，样子一样、换成强调色。">
      <Row name="提示条">
        <Button onClick={() => showToast('已将「黄昏街拍的提示词」移到废纸篓', { icon: 'trash', actions: [{ label: '撤销', onClick: did('撤销') }] })} data-part="toast-undo">
          移到废纸篓
        </Button>
        <Button
          onClick={() => showToast('已补充到「手冲发酸怎么调」', { icon: 'book', actions: [{ label: '撤销', onClick: did('撤销') }, { label: '查看', onClick: did('查看') }] })}
          data-part="toast-two"
        >
          存到知识库
        </Button>
        <Button onClick={() => showToast('已复制文件路径，可粘贴给 AI 读取', { icon: 'copy' })} data-part="toast-plain">
          复制路径
        </Button>
        <Button onClick={() => [1, 2, 3, 4].forEach((n) => showToast(`第 ${n} 条做完了`))} data-part="toast-many">
          一下出四条
        </Button>
        <span className="ds-caption" data-part="toast-result">
          点了：{clicked}
        </span>
      </Row>
      <Row name="确认框">
        <Button variant="danger" onClick={ask} data-part="confirm-button">
          彻底删除
        </Button>
        <Button onClick={choose} data-part="choice-button">
          打开下载
        </Button>
        <span className="ds-caption" data-part="confirm-result">
          选了：{answer}
        </span>
      </Row>
      <Row name="弹出窗口">
        <Button onClick={() => setSheet(true)} data-part="sheet-button">
          了解更多
        </Button>
        <span className="ds-caption" data-part="sheet-result">
          按了：{sheetAnswer}
        </span>
        <Sheet
          open={sheet}
          onClose={shut('Esc')}
          title="语义搜索"
          width="narrow"
          foot={
            <>
              <Button onClick={shut('以后再说')}>以后再说</Button>
              <Button variant="primary" onClick={shut('下载')}>
                下载并开启
              </Button>
            </>
          }
        >
          <p className="ds-caption">从窗口顶上滑下来：↩ 是右下角的蓝色按钮，Esc 关，Tab 只在窗口里转；关上以后焦点回到「了解更多」。</p>
          <Disclosure label="详细信息">
            <Facts rows={[['运行环境（Python）', '0.1 GB'], ['PyTorch 及相关库', '1.0 GB'], ['Qwen3-VL-Embedding-2B 模型', '4.3 GB']]} />
          </Disclosure>
        </Sheet>
      </Row>
    </Section>
  );
}
