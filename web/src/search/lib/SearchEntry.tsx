// 侧栏最上面的「搜索全部内容」（第 18 张工单，DESIGN.md「布局」，新原型 搜索面板.js 的 sx-entry）：长得像搜索框的按钮（玻璃上的白框），
// 点了打开搜索面板、什么条件都不放（搜全部，⇧⌘F 也是）。它自己从不放胶囊，所以总是一行；和下面的行同一条边：
// 放大镜在图标那一列里，字从文字那一列开始，⇧⌘F 靠右。
import { Icon } from '../../icons';
import { useKeyText } from '../../shortcuts';
import { BLANK } from './panel';
import { openSearch } from './panelStore';
import './search.css';

export function SearchEntry() {
  const key = useKeyText()('findAll');
  return (
    <button type="button" className="search-entry part-focus" onClick={() => openSearch(BLANK)}>
      <Icon name="search" size="md" />
      <span className="search-entry-label">搜索全部内容</span>
      {key && <kbd className="search-entry-key">{key}</kbd>}
    </button>
  );
}
