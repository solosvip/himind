// 零件里浮起来的那几样要一个地方画：每个页面的根上挂一次 <PartsLayer />。
// 菜单（FloatLayer）、悬停说明、右下角的提示条、确认框，各画在自己那一层，都挂在 body 上。
import { ConfirmLayer } from './confirm/ConfirmLayer';
import { FloatLayer } from './float/FloatLayer';
import { TooltipLayer } from './float/TooltipLayer';
import { ToastLayer } from './toast/ToastLayer';

export function PartsLayer() {
  return (
    <>
      <FloatLayer />
      <TooltipLayer />
      <ToastLayer />
      <ConfirmLayer />
    </>
  );
}
