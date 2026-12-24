// 弹出窗口页头右边的步骤条（整理备份、装插件的引导共用；照新原型 样式-知识库.css 的 ing-steps）：一步一个圆加名字，步和步之间一小段线。
// 正在的那一步是深色圆，做完的是绿色的勾；done 是最后一步也做完了（整理备份做完时三步都打勾）。
// 名字包在 step-bar-name 里：放得窄的地方（安装插件的引导，窗口窄时）可以只留正在的那一步的名字。
import { Icon } from '../../icons';
import './stepBar.css';

export function StepBar({ steps, at, done = false }: { steps: readonly string[]; at: number; done?: boolean }) {
  const state = (i: number) => (i < at || (done && i === at) ? 'done' : i === at ? 'on' : undefined);
  return (
    <span className="step-bar" aria-label={`第 ${at + 1} 步，共 ${steps.length} 步：${steps[at]}`}>
      {steps.map((name, i) => (
        <span key={name} className="step-bar-wrap">
          {i > 0 && <span className="step-bar-line" />}
          <span className="step-bar-step" data-state={state(i)}>
            <i>{state(i) === 'done' ? <Icon name="check" size="sm" /> : i + 1}</i>
            <span className="step-bar-name">{name}</span>
          </span>
        </span>
      ))}
    </span>
  );
}
