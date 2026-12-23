"""全链路检查停下时说清停在哪（工具/全链路检查/停在哪.sh，待定 208）：拿 跑检查.sh、小工具.sh 里真的收场、算式子、挂钩子那几段
搭一个小台子，算式子用假的 curl，source 一个片段，看停下时印什么、$(…) 里出错会不会提前收场。"""
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

这里 = Path(__file__).resolve().parent
全链路脚本 = 这里 / '全链路检查' / '跑检查.sh'
小工具脚本 = 这里 / '全链路检查' / '小工具.sh'
停在哪脚本 = 这里 / '全链路检查' / '停在哪.sh'

# 收场要用的变量照全链路检查的样子先设空，跑的是存钥匙的那一串；钥匙串、设置那几条命令换成假的；
# 假 curl：照 fake_code、fake_body 回（默认网页算出错）；000 是没连上，不写结果文件
开头 = r'''
set -euo pipefail
zmodload zsh/datetime
here=${0:A:h}
work=$here
bundle_id=probe keys_service=probe tg_service=probe control_port=1
keyed=(备份) e2e_chain=备份
toasts_stay="window.__toastsStay ??= true;"
agent_pid="" shell_pid="" control_pid="" media_pid="" ai_pid="" tg_pid="" s3_pid="" hang_pid="" cleaned=""
security() { return 1; }
defaults() { return 1; }
ci_keychain_close() { print -r -- "（收场）"; }
curl() {
  [[ ${fake_code:-500} == 000 ]] && { print -n 000; return 7; }
  print -r -- "${fake_body:-TypeError: 编的报错}" >$work/ev.txt
  print -n ${fake_code:-500}
}
'''


def 台子():
    文本 = 全链路脚本.read_text() + 小工具脚本.read_text()

    def 函数(名字):
        return re.search(rf'^{名字}\(\) \{{\n.*?^\}}', 文本, re.M | re.S).group(0)

    钩子 = [行 for 行 in 文本.splitlines() if 行.startswith(('exec {scene_out}', "trap 'cleanup"))]
    return '\n'.join([开头, f'source {停在哪脚本}', 函数('stop'), 函数('cleanup'), *钩子, 函数('ev'), 'source $here/片段.sh', ''])


class 停下时印什么测试(unittest.TestCase):
    def 跑(self, *片段):
        """片段从第 2 行写起（第 1 行是占位）。回：(退出码, 输出)"""
        目录 = tempfile.TemporaryDirectory()  # Mac 自带的 python3 是 3.9，没有 enterContext
        self.addCleanup(目录.cleanup)
        临时 = Path(目录.name)
        (临时 / '台子.sh').write_text(台子())
        (临时 / '片段.sh').write_text('\n'.join([': 占位', *片段, '']))
        结果 = subprocess.run(['zsh', str(临时 / '台子.sh')], capture_output=True, text=True, timeout=30)
        return 结果.returncode, 结果.stdout + 结果.stderr

    def test_不存钥匙的那一串收场_不碰钥匙串(self):
        # 防：一台机器上同时跑两串，先完的那串把另一串存的密钥删了、把它在用的默认钥匙串换走
        码, 输出 = self.跑('e2e_chain=窗口', 'false', 'print 走到下一句')
        self.assertNotEqual(码, 0, 输出)
        self.assertIn('停在 片段.sh 第 3 行：false', 输出)
        self.assertNotIn('（收场）', 输出)

    def test_不出声的一句没过_印出是片段第几行和网页回了什么(self):
        # 防：只印到 source 那一行，说不出是哪一句
        码, 输出 = self.跑('ev "button.click()" >/dev/null', 'print 走到下一句')
        self.assertNotEqual(码, 0, 输出)
        self.assertIn('停在 片段.sh 第 2 行：ev "button.click()" >/dev/null', 输出)
        self.assertIn('网页里最后一回没算成：回 500：TypeError: 编的报错', 输出)
        self.assertNotIn('走到下一句', 输出)

    def test_函数里没过_叫它的那一行和里面那一行都印(self):
        码, 输出 = self.跑('wait_for() {', '  ev "x" >/dev/null', '}', 'wait_for')
        self.assertNotEqual(码, 0, 输出)
        self.assertIn('停在 片段.sh 第 5 行：wait_for', 输出)
        self.assertIn('停在 片段.sh 第 3 行：  ev "x" >/dev/null', 输出)

    def test_子进程里出错不往外传_不提前收场(self):
        # 防：$(…) 里就把检查版关了，外面还接着跑
        码, 输出 = self.跑('print -r -- "值：$(ev x)"', 'print 走到下一句')
        self.assertEqual(码, 0, 输出)
        self.assertNotIn('停在 ', 输出)
        self.assertLess(输出.index('走到下一句'), 输出.index('（收场）'), 输出)

    def test_赋值里出错_只报一回(self):
        码, 输出 = self.跑('copied=$(ev x)')
        self.assertNotEqual(码, 0, 输出)
        self.assertEqual(输出.count('停在 片段.sh 第 2 行'), 1, 输出)
        self.assertEqual(输出.count('（收场）'), 1, 输出)

    def test_没连上_不把上一回的结果当这回的(self):
        码, 输出 = self.跑('fake_code=200 fake_body=上一回的结果', 'ev a >/dev/null', 'fake_code=000', 'ev b >/dev/null')
        self.assertNotEqual(码, 0, 输出)
        self.assertIn('网页里最后一回没算成：回 000：', 输出)
        self.assertNotIn('上一回的结果', 输出)

    def test_后来算成了_停在别处时不再提(self):
        码, 输出 = self.跑('ev x >/dev/null || true', 'fake_code=200', 'ev y >/dev/null', 'false')
        self.assertIn('停在 片段.sh 第 5 行：false', 输出)
        self.assertNotIn('网页里最后一回没算成', 输出)


if __name__ == '__main__':
    unittest.main()
