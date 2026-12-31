// 废纸篓里墙上面的那一句，后面跟着「清空」（先确认）。空了不画。
import { BinNote } from '../../parts';
import './binLine.css';

export const BinLine = ({ onEmpty }: { onEmpty(): void }) => <BinNote className="prompt-bin" onEmpty={onEmpty} />;
