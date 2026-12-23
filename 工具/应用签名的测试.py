"""签名核对：要装的新版缺一个程序就停；已经装着的旧版只核对它带着的（v0.4.102 以前的旧版没有 restic，第一次升级不能卡在这里）。"""
import hashlib
import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from 应用签名 import 正式编号, 约定的证书, 验证

编的证书 = 'Developer ID Application: Some One (ABCDE12345)'


class 签名核对测试(unittest.TestCase):
    def setUp(self):
        临时 = tempfile.TemporaryDirectory()
        self.addCleanup(临时.cleanup)
        self.应用 = Path(临时.name) / 'himind.app'
        (self.应用 / 'Contents/MacOS').mkdir(parents=True)
        with (self.应用 / 'Contents/Info.plist').open('wb') as 文件:
            plistlib.dump({'CFBundleIdentifier': 正式编号}, 文件)
        for 程序 in ('Shell', 'Agent'):
            (self.应用 / 'Contents/MacOS' / 程序).write_bytes(b'')
        # 钥匙串是外部边界：跑检查的机器上没有那张证书
        证书 = patch('应用签名.约定的证书', return_value=编的证书)
        证书.start()
        self.addCleanup(证书.stop)
        # codesign 是外部边界：只看它被叫去核对了哪些文件
        核对 = patch('应用签名.subprocess.run')
        self.核对 = 核对.start()
        self.addCleanup(核对.stop)

    def 核对过的(self):
        return [Path(调用.args[0][-1]).name for 调用 in self.核对.call_args_list]

    def test_要装的新版少了restic就停(self):
        with self.assertRaisesRegex(ValueError, '少了 restic'):
            验证(self.应用, 正式编号)

    def test_装着的旧版没有restic照样核对它带着的(self):
        验证(self.应用, 正式编号, 齐全=False)
        self.assertEqual(self.核对过的(), ['himind.app', 'Agent'])

    def test_带着restic的都核对(self):
        (self.应用 / 'Contents/MacOS/restic').write_bytes(b'')
        验证(self.应用, 正式编号)
        self.assertEqual(self.核对过的(), ['himind.app', 'Agent', 'restic'])
        self.assertIn('identifier "com.suxingxing.himind.restic"', self.核对.call_args_list[2].args[0][4])

    def test_核对时写明证书全名和团队(self):
        验证(self.应用, 正式编号, 齐全=False)
        要求 = self.核对.call_args_list[0].args[0][5]
        self.assertIn('subject.CN] = "%s"' % 编的证书, 要求)
        self.assertIn('subject.OU] = "ABCDE12345"', 要求)


class 找证书测试(unittest.TestCase):
    """仓库里只有约定那张证书的指纹，全名从钥匙串里找。"""

    def 钥匙串里有(self, *全名):
        行 = ''.join('  %d) %s "%s"\n' % (i, 'A' * 40, 名) for i, 名 in enumerate(全名, 1))
        return patch('应用签名.subprocess.check_output', return_value=行)

    def test_指纹对得上的那张才用(self):
        指纹 = hashlib.sha256(编的证书.encode()).hexdigest()
        with patch('应用签名.约定的指纹', 指纹), self.钥匙串里有('Apple Development: Some One (XXXXXXXXXX)', 编的证书):
            self.assertEqual(约定的证书(), 编的证书)

    def test_没有约定的那张就停不拿别的顶(self):
        with self.钥匙串里有('Developer ID Application: Another One (ZZZZZ99999)'):
            with self.assertRaisesRegex(RuntimeError, '不换证书'):
                约定的证书()


if __name__ == '__main__':
    unittest.main()
