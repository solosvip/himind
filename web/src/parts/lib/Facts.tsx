// 要点块（DESIGN.md「零件」的确认框，待定第 35 张）：一块灰底的几行，左边灰字写是什么、右边写数。
// 弹框里的数字和要点单独排、不埋在句子里（「十五、界面文字」）：图片 50 张 / 视频 9 个 / 大小 约 285 MB。
// 要点下面可以接几条（list）：一条一行，左边写是哪一条（太长的截掉写「…」），右边灰字写它是什么；没列全的最后一行灰字写还有几条（more）。
// 旧 Mac 多存的收藏并入这台时列前几条（备份整理第 11 张）。
import './facts.css';

export type Fact = readonly [label: string, value: string];

export function Facts({ rows, list = [], more = '', id }: { rows: readonly Fact[]; list?: readonly Fact[]; more?: string; id?: string }) {
  return (
    <dl className="facts" id={id}>
      {rows.map(([label, value]) => (
        <div key={label} className="facts-row">
          <dt>{label}</dt>
          <dd>{value}</dd>
        </div>
      ))}
      {list.length > 0 && (
        <div className="facts-list">
          {list.map(([label, value], index) => (
            <div key={index} className="facts-item">
              <dt title={label}>{label}</dt>
              <dd>{value}</dd>
            </div>
          ))}
          {more && <div className="facts-more">{more}</div>}
        </div>
      )}
    </dl>
  );
}
