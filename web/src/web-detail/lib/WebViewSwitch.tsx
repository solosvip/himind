// 工具栏上的「原版 | 正文」（网页这条线第 03 张）：原版、正文都存下了才有。
import { Segmented, type SegmentedOption } from '../../parts';
import { setWebView, useWebView, type WebView } from './webView';

const OPTIONS: readonly SegmentedOption<WebView>[] = [
  { value: 'page', label: '原版' },
  { value: 'text', label: '正文' },
];

export function WebViewSwitch() {
  const view = useWebView();
  return view && <Segmented options={OPTIONS} value={view} onChange={setWebView} label="看原版还是正文" />;
}
