// 知识库的一页没要到：后台没开说后台，别的说清是哪一样打不开（主题、分支、条目可能是被删掉、并走了）。
// 后台没开时，标题说连不上，说明只说接下来会怎样；顶上平常那一行提示照 data-offline 收起来（app 的 offlineNote.css），读屏改念这一处。
import { Button, EmptyState } from '../../parts';

interface FailedProps {
  offline: boolean;
  message: string;
  again(): void;
  title?: string;
}

export function Failed({ offline, message, again, title = '无法读取知识库' }: FailedProps) {
  return (
    <div role="status" data-offline={offline ? '' : undefined}>
      <EmptyState icon="alert" title={offline ? '无法连接后台' : title} note={offline ? '后台恢复后会自动重新连接。' : message}>
        <Button size="sm" onClick={again}>
          重试
        </Button>
      </EmptyState>
    </div>
  );
}
