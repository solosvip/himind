// 设计规范页：每个零件的各种状态都在这一页上能看到、能点（第 1 段第 07 张工单）。
// 只在检查里打开：网页检查（web/checks）在这里按真鼠标、真键盘核对零件的反馈，截图对比（第 08 张工单）也拍这一页。
import { ButtonsSection } from './ButtonsSection';
import { CapsulesSection } from './CapsulesSection';
import { FeedbackSection } from './FeedbackSection';
import { FieldsSection } from './FieldsSection';
import { FloatSection } from './FloatSection';
import { IconsSection } from './IconsSection';
import { PartsLayer } from '../../parts';
import { PicturesSection } from './PicturesSection';
import { RowsSection } from './RowsSection';
import { SmallPartsSection } from './SmallPartsSection';
import './designSpec.css';

export function DesignSpec() {
  return (
    <main className="ds">
      <header className="ds-head">
        <h1 className="ds-h1">himind 设计规范</h1>
        <p className="ds-note">公用零件的全貌。数值都在 DESIGN.md 的令牌区，零件只引用令牌；页面只拼这些零件，不另做一种。</p>
      </header>
      <ButtonsSection />
      <CapsulesSection />
      <SmallPartsSection />
      <PicturesSection />
      <FieldsSection />
      <FloatSection />
      <FeedbackSection />
      <RowsSection />
      <IconsSection />
      <PartsLayer />
    </main>
  );
}
