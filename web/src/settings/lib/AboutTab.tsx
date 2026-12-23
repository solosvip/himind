// 设置的「关于」页（第 21 张工单）：himind 里用到的开源软件和它们的许可（名单在 openSource.ts）。
// 点许可的名字在浏览器里打开许可证全文：窗口里只开 himind 自己的网页，点了网上的链接外框交给浏览器（WebController）；不写 target="_blank"，那样外框收不到。
import { Group, Row } from './Group';
import { COMPONENTS } from './openSource';

export function AboutTab() {
  return (
    <Group title="开源软件" note="himind 使用了以下开源软件，感谢它们的作者。" data-group="开源软件">
      {COMPONENTS.map((component) => (
        <Row key={component.name} label={`${component.name} ${component.version}`} desc={component.use} data-row={component.name}>
          <a className="set-link part-focus" href={component.url} aria-label={`${component.name} 的许可证：${component.license}`}>
            {component.license}
          </a>
        </Row>
      ))}
    </Group>
  );
}
