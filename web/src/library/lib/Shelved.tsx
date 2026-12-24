// 按一栏分组的列表（提示词和工具照用途、写作方法照内容类型）：要来的铺成一串，组名和几条竖着写在左边。
import type { EntryRow } from '../../bridge';
import type { Listing } from '../../knowledge';

export function shelved(listing: Listing) {
  const rows: EntryRow[] = [];
  const sections = [];
  for (const section of listing.sections) {
    if (section.name !== null && section.rows.length) {
      sections.push({
        key: section.name,
        from: rows.length,
        head: (
          <h2 className="kb-shelf">
            <span>{section.name}</span>
            <small>{section.total}</small>
          </h2>
        ),
      });
    }
    rows.push(...section.rows);
  }
  return { rows, sections: sections.length ? sections : undefined };
}
