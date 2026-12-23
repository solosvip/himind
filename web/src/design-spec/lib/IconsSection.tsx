// 图标：全部图标（中号），和同一个图标的四档大小；给用户的分类挑的那一批另列，照名单分组
import { categoryIconList, Icon, iconNames, type CategoryIconName, type IconSize } from '../../icons';
import { Row, Section } from './Section';

const sizes: IconSize[] = ['sm', 'md', 'lg', 'xl'];

export function IconsSection() {
  return (
    <Section id="icons" title="图标" note="苹果的 SF Symbols 原样导出（swift 工具/导出图标.swift），平台标志自己画。四档：11 行里的小按钮、13 侧栏菜单列表、15 工具栏、22 空状态和确认框。">
      <Row name="四档大小">
        {sizes.map((size) => (
          <span key={size} className="ds-inline" data-icon-size={size}>
            <Icon name="search" size={size} /> {size}
          </span>
        ))}
      </Row>
      <ul className="ds-icons" aria-label="全部图标">
        {iconNames.map((name) => (
          <li key={name} className="ds-icon" data-icon={name}>
            <Icon name={name} size="lg" />
            <span>{name}</span>
          </li>
        ))}
      </ul>
      {[...new Set(categoryIconList.map((one) => one.group))].map((group) => (
        <div key={group}>
          <p className="ds-note">分类图标 · {group}</p>
          <ul className="ds-icons" aria-label={`分类图标：${group}`}>
            {categoryIconList
              .filter((one) => one.group === group)
              .map((one) => (
                <li key={one.name} className="ds-icon" data-category-icon={one.name}>
                  <Icon name={`cat-${one.name}` as CategoryIconName} size="lg" />
                  <span>{one.words[0].replace('~', '')}</span>
                </li>
              ))}
          </ul>
        </div>
      ))}
    </Section>
  );
}
