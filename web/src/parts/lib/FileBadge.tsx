// 文件的类型角标（第 33 张工单，照新原型 文件.js 的 badge）：写着「PDF」「MD」「DOC」「TXT」，PDF 红、MD 蓝、别的灰；列表一条左边那一格和头像一样大，详情头上是大一点的竖着的小卡片
import './fileBadge.css';

// 角标都是两三个字母，Word 也写 DOC（不写 DOCX）；文件名那里后缀照旧
const SHOWN: Record<string, string> = { DOCX: 'DOC' };

export function FileBadge({ ext, big = false }: { ext: string; big?: boolean }) {
  return (
    <span className="file-badge" data-ext={ext.toLowerCase()} data-big={big ? '' : undefined} aria-hidden="true">
      {SHOWN[ext] ?? ext}
    </span>
  );
}
