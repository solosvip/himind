// 按钮：主要、次要、危险、写成一段字的，各自默认、带图标、小号、不能点、在做；点了的次数写在旁边，检查靠它看「在做时点了不算」。
// 最后是写成一段字的链接：和一段字的按钮一个样子，点了交给浏览器打开（打开原帖）
import { useState } from 'react';
import { Button, TextLink, type ButtonProps } from '../../parts';
import { Row, Section } from './Section';

const variants: [NonNullable<ButtonProps['variant']>, string, string][] = [
  ['primary', '主要', '确认入库'],
  ['secondary', '次要', '取消'],
  ['danger', '危险', '彻底删除'],
  ['plain', '一段字', '查看'],
];

export function ButtonsSection() {
  const [clicks, setClicks] = useState(0);
  const click = () => setClicks((n) => n + 1);
  return (
    <Section id="buttons" title="按钮" note="悬停、按下在底色上再盖一层灰；不能点的、在做的不跟着鼠标变。在做时图标换成呼吸的小点，点了不算。">
      {variants.map(([variant, name, text]) => (
        <Row key={variant} name={name}>
          <Button variant={variant} onClick={click} data-part={`button-${variant}`}>
            {text}
          </Button>
          <Button variant={variant} icon="check" onClick={click}>
            {text}
          </Button>
          <Button variant={variant} size="sm" onClick={click}>
            {text}
          </Button>
          <Button variant={variant} disabled data-part={`button-${variant}-disabled`}>
            不能点
          </Button>
          <Button variant={variant} busy icon="check" onClick={click} data-part={`button-${variant}-busy`}>
            在做
          </Button>
        </Row>
      ))}
      <Row name="一段字的链接">
        <TextLink href="https://x.com/amu_tools/status/1" data-part="text-link">
          打开原帖
        </TextLink>
      </Row>
      <p className="ds-caption" data-part="button-clicks">
        点了 {clicks} 次
      </p>
    </Section>
  );
}
