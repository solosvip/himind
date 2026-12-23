"""打包写进 himind 的版本号：版本管理里最大的那一版，按数比，不管条目排在哪。"""
import unittest

from 取版本号 import 最新版本


def 条目(*版本们):
    return ''.join('## v%s｜2026-12-08｜标题\n\n- 改了什么：一句\n\n' % 版本 for 版本 in 版本们)


class 取版本号测试(unittest.TestCase):
    def test_新条目插在前面也取最大的那版(self):
        # 2026-12-08 真出过：440～444 插在 439 前面，打出来的 himind 写 0.4.439
        self.assertEqual(最新版本('# 版本管理\n\n' + 条目('0.4.438', '0.4.444', '0.4.443', '0.4.439')), '0.4.444')

    def test_按数比不按字比(self):
        self.assertEqual(最新版本(条目('0.4.10', '0.4.9')), '0.4.10')
        self.assertEqual(最新版本(条目('0.9.99', '0.10.0')), '0.10.0')

    def test_正文里提到的版本不算(self):
        正文 = 条目('0.4.5') + '- 适合回退到此的情形：回到 v0.4.9 以前\n## 说明 v0.4.8｜不是条目\n'
        self.assertEqual(最新版本(正文), '0.4.5')

    def test_一条都没有就报错(self):
        with self.assertRaisesRegex(ValueError, '没有'):
            最新版本('# 版本管理\n\n还没有条目\n')


if __name__ == '__main__':
    unittest.main()
