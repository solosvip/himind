#!/usr/bin/env python3
"""工具/做快捷指令.py 的小测试：快捷指令记进的列表和后台看的是同一个；只在分享菜单里、收链接；
每一步引用的都是前面真有的那一步；写出来的是苹果认得的二进制属性列表。

用法（在仓库根目录运行）：python3 工具/做快捷指令的测试.py
工具/跑检查.sh 的「规则」和「快」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（CI 虚拟机里是 3.9）。
"""

import plistlib
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 做快捷指令 as 工具  # noqa: E402


def 引用(值):
    """一个参数里引用了哪几步的结果"""
    if isinstance(值, dict):
        found = [值['OutputUUID']] if 'OutputUUID' in 值 else []
        for v in 值.values():
            found += 引用(v)
        return found
    if isinstance(值, list):
        return [x for v in 值 for x in 引用(v)]
    return []


class 做快捷指令(unittest.TestCase):
    def setUp(self):
        self.指令 = 工具.快捷指令()
        self.动作 = self.指令['WFWorkflowActions']

    def test_记进后台看的那个列表(self):
        # 防：改了后台看的列表名，快捷指令还往旧的那个里记，手机记的永远收不到
        记 = [a for a in self.动作 if a['WFWorkflowActionIdentifier'] == 'is.workflow.actions.addnewreminder']
        self.assertEqual(len(记), 1)
        参数 = 记[0]['WFWorkflowActionParameters']
        # 防：列表名直接写成字，系统不认、不报错，悄悄记进用户默认的那个列表（2026-12-14 在 Mac 上真跑试出来的）
        名字 = next(a for a in self.动作 if a['WFWorkflowActionIdentifier'] == 'is.workflow.actions.gettext')['WFWorkflowActionParameters']
        self.assertEqual(名字['WFTextActionText'], 'himind')
        self.assertEqual(工具.列表名字(), 'himind')
        for 格子 in ('WFCalendarItemCalendar', 'WFCalendarDescriptor'):
            self.assertEqual(参数[格子]['WFSerializationType'], 'WFTextTokenAttachment')
            self.assertEqual(引用(参数[格子]), [名字['UUID']])
        self.assertEqual(参数['WFAlertEnabled'], 'No Alert', '不定时间，手机不会响')

    def test_只在分享菜单里收链接(self):
        self.assertEqual(self.指令['WFWorkflowTypes'], ['ActionExtension'])
        self.assertIn('WFURLContentItem', self.指令['WFWorkflowInputContentItemClasses'])
        self.assertEqual(self.指令['WFWorkflowName'], '存到 himind')

    def test_打字的格子里变量照字的写法(self):
        # 防：照「单个变量」写，系统当成没填：存出来的文件是空的，文件名里也没有时间，通知还说「已交给」（2026-12-14 用户手机上遇到）
        打字的 = {'is.workflow.actions.detect.link': ['WFInput'], 'is.workflow.actions.addnewreminder': ['WFCalendarItemTitle']}
        查过 = set()
        for a in self.动作:
            for 名 in 打字的.get(a['WFWorkflowActionIdentifier'], []):
                值 = a['WFWorkflowActionParameters'][名]
                self.assertEqual(值['WFSerializationType'], 'WFTextTokenString', a['WFWorkflowActionIdentifier'])
                for 位置 in 值['Value']['attachmentsByRange']:
                    第几 = int(位置.strip('{}').split(',')[0])
                    self.assertEqual(值['Value']['string'][第几], '\ufffc', '变量的位置要对着那个占位的字')
                查过.add(a['WFWorkflowActionIdentifier'])
        self.assertEqual(查过, set(打字的))

    def test_没有链接不存也不说交出去了(self):
        名 = [a['WFWorkflowActionIdentifier'].split('.')[-1] for a in self.动作]
        self.assertEqual(名, ['link', 'conditional', 'gettext', 'addnewreminder', 'notification', 'conditional', 'notification', 'conditional'])
        如果 = [a['WFWorkflowActionParameters'] for a in self.动作 if a['WFWorkflowActionIdentifier'].endswith('conditional')]
        self.assertEqual([p['WFControlFlowMode'] for p in 如果], [0, 1, 2])
        self.assertEqual(len({p['GroupingIdentifier'] for p in 如果}), 1)
        self.assertEqual(如果[0]['WFCondition'], 100, '100 是「有任何值」')
        self.assertIn('未保存', self.动作[6]['WFWorkflowActionParameters']['WFNotificationActionBody'])

    def test_通知不写标题(self):
        # 防：系统自己会写一遍快捷指令的名字，再写标题就是两遍「存到 himind」（2026-12-14 用户看到）
        for a in self.动作:
            if a['WFWorkflowActionIdentifier'].endswith('notification'):
                self.assertNotIn('WFNotificationActionTitle', a['WFWorkflowActionParameters'])

    def test_干活的每一步都有固定编号(self):
        # 防：iPhone 的「始终允许」照步骤的编号记，没写编号的每跑一回换一个，点过多少回都还问（2026-12-14 用户手机上「存文件」那一步）
        def 编号们(动作):
            return [a['WFWorkflowActionParameters'].get('UUID') for a in 动作 if not a['WFWorkflowActionIdentifier'].endswith('conditional')]
        有的 = 编号们(self.动作)
        self.assertNotIn(None, 有的)
        self.assertEqual(len(set(有的)), len(有的), '两步用了同一个编号')
        self.assertEqual(有的, 编号们(工具.快捷指令()['WFWorkflowActions']), '再做一遍编号变了：换新的以后又要重新点')

    def test_引用的都是前面的步(self):
        # 防：拼错了编号，快捷指令里那一步是空的，存进去的文件什么都没有
        见过 = set()
        for a in self.动作:
            参数 = a['WFWorkflowActionParameters']
            for 编号 in 引用(参数):
                self.assertIn(编号, 见过, a['WFWorkflowActionIdentifier'])
            if 'UUID' in 参数:
                见过.add(参数['UUID'])
        self.assertGreater(len(见过), 0)

    def test_写成二进制属性列表(self):
        with tempfile.TemporaryDirectory() as 目录:
            文件 = Path(目录) / 'a.shortcut'
            self.assertEqual(工具.main([str(文件)]), 0)
            self.assertTrue(文件.read_bytes().startswith(b'bplist00'))
            self.assertEqual(plistlib.loads(文件.read_bytes())['WFWorkflowName'], '存到 himind')
            self.assertEqual(工具.main([str(Path(目录) / 'a.txt')]), 2)


if __name__ == '__main__':
    unittest.main()
