"""分Swift测试：一条不漏、一条不重、每台机器分得一样；没量过的组也分得进去；筛选只认这几组；漏跑的对得出来。"""
import re
import unittest

import 分Swift测试 as 分法

印的 = '''Building for debugging...
[3/3] Write swift-version.txt
Build complete! (0.52s)
AgentTests.BackupTests/routes()
AgentTests.BackupTests/size(_:limit:)
AgentTests.BackupTestsMore/one()
AgentTests.TidyTests/Inner/deep()
SharedTests.WindowAPITests/decodes()
ShellTests.alone()
'''
用时 = 分法.读用时('# 说明\nAgentTests.BackupTests\t2\t40\nAgentTests.TidyTests\t1\t30.5\nSharedTests.WindowAPITests\t2\t0.2\n')


class 分Swift测试(unittest.TestCase):
    def test_名单只收测试那几行_组里再分的也算同一组(self):
        名单 = 分法.读名单(印的)
        self.assertEqual(名单, {
            'AgentTests.BackupTests': ['AgentTests.BackupTests.routes()', 'AgentTests.BackupTests.size(_:limit:)'],
            'AgentTests.BackupTestsMore': ['AgentTests.BackupTestsMore.one()'],
            'AgentTests.TidyTests': ['AgentTests.TidyTests.Inner.deep()'],
            'SharedTests.WindowAPITests': ['SharedTests.WindowAPITests.decodes()'],
            'ShellTests.alone': ['ShellTests.alone()'],
        })

    def test_一条不漏一条不重_几份都一样(self):
        名单 = {f'AgentTests.G{i}Tests': [f'AgentTests.G{i}Tests.t{j}()' for j in range(i % 7 + 1)] for i in range(200)}
        表 = {f'AgentTests.G{i}Tests': (i % 7 + 1, (i * 37 % 91) / 3) for i in range(0, 200, 2)}
        for 份数 in (1, 2, 3, 5):
            份们, 手上 = 分法.分(名单, 表, 份数)
            self.assertEqual(sorted(sum(份们, [])), sorted(名单))
            self.assertEqual((份们, 手上), 分法.分(dict(reversed(list(名单.items()))), 表, 份数), '名单先后不一样，分出来也一样')
            self.assertLess(max(手上) - min(手上), 31, '差不过最慢的一组')

    def test_没量过的组照每条的中间值估(self):
        self.assertAlmostEqual(分法.估('AgentTests.BackupTests', 3, 用时), 60, msg='多了一条，照每条平均加')
        self.assertAlmostEqual(分法.估('AgentTests.NewTests', 2, 用时), 40, msg='每条的中间值 20 秒')
        self.assertGreater(分法.估('AgentTests.NewTests', 2, {}), 0)
        self.assertGreater(分法.估('AgentTests.NewTests', 2, {'别的': (1, 0.0)}), 0, '不能估成 0 秒：都是 0 就全挤到第一份去了')

    def test_筛选只认这几条(self):
        要 = ['AgentTests.BackupTests/routes()', 'AgentTests.BackupTests/size(_:limit:)', 'AgentTests.TidyTests/Inner/deep()', 'ShellTests.alone()']
        式子 = re.compile(分法.筛选这些({分法.归一(名) for 名 in 要}))
        后面 = '/File.swift:1:2'
        认 = [名 for 名 in ('AgentTests.BackupTests/routes()', 'AgentTests.BackupTests/size(_:limit:)', 'AgentTests.BackupTests/size(_:)',
                           'AgentTests.BackupTests/moreroutes()', 'AgentTests.BackupTestsMore/routes()', 'AgentTests.TidyTests/Inner/deep()',
                           'AgentTests.TidyTests/deep()', 'ShellTests.alone()', 'ShellTests.alone2()') if 式子.search(名 + 后面)]
        self.assertEqual(认, 要)

    def test_只在Mac的从源码里认(self):
        源码 = """
@Suite(.serialized) struct APPTests {
    @Test("两边都跑") func both() {}
    #if os(macOS)
    // 说明
    @Test("只在 Mac", arguments: [1])
    func mac(one: Int) async throws {}
    static func helper() {}
    #else
    @Test func other() {}
    #endif
    @Test func after() {}
}
#if os(macOS)
@Suite(.serialized)
struct WholeTests {
    @Test func whole() {}
}
#endif
"""
        self.assertEqual(分法.只在Mac(源码), ['APPTests.mac', 'WholeTests.whole'])


if __name__ == '__main__':
    unittest.main()
