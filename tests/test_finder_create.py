import io, json, os, sys, tempfile, unittest, zipfile
from pathlib import Path
from contextlib import redirect_stdout
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'finder'))
import finder_tools as f


class Creation(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        env = patch.dict(os.environ, FINDER_TOOLS_TEST_DIR=str(self.root))
        env.start()
        self.addCleanup(env.stop)

    def rows(self, query, cmd='mk'):
        buf = io.StringIO()
        with redirect_stdout(buf):
            f.preview_create(cmd,query)
        return json.loads(buf.getvalue())['items']

    def test_paths(self):
        for q in ('./实验 数据/原始/记录.md',str(self.root)+'/实验 数据/原始/记录.md','实验 数据/原始 :: 记录.md'):
            self.assertEqual(f.split_request('mk',q)[:2],(self.root/'实验 数据/原始','记录.md'))
        for q in ('桌面/报告.docx','~/Desktop/报告.docx','Desktop/报告.docx'):
            self.assertEqual(f.split_request('mk',q)[0],(Path.home()/'Desktop').resolve())

    def test_sentences(self):
        for q,expected in [('帮我在桌面建个叫组会的 Word 文档','组会.docx'),('在下载文件夹创建一个Excel表格叫样方','样方.xlsx'),('Excel 数据','数据.xlsx'),('开题 PPT','开题.pptx'),('建一个Word文档','未命名.docx'),('新建文档.docx','新建文档.docx'),('建设计划','建设计划'),('-- Word 数据','Word 数据'),('README','README')]:
            self.assertEqual(f.split_request('mk',q)[1],expected,q)
        self.assertEqual(f.split_request('mk','在桌面新建一个叫实验的文件夹')[2],'folder')

    def test_formats(self):
        rows = self.rows('')
        self.assertEqual(len(rows),8)
        for r in rows:
            arg = json.loads(r['arg'])
            f.perform(arg)
            file = self.root/arg['name']
            self.assertTrue(file.is_file())
            if file.suffix in ('.docx','.xlsx','.pptx','.xmind'):
                with zipfile.ZipFile(file) as z:
                    self.assertIsNone(z.testzip())
                    if file.suffix=='.xmind':
                        self.assertEqual(json.loads(z.read('content.json'))[0]['rootTopic']['title'],file.stem)
            if file.suffix=='.pdf':
                self.assertTrue(file.read_bytes().startswith(b'%PDF'))
        self.assertTrue(all(' 2.' in r['title'] for r in self.rows('')))

    def test_no_overwrite(self):
        q='资料/第一组/记录.txt'
        a=json.loads(self.rows(q)[0]['arg'])
        self.assertFalse((self.root/'资料').exists())
        f.perform(a)
        (self.root/q).write_text('原文')
        with self.assertRaises(FileExistsError):
            f.perform(a)
        rows=self.rows(q)
        self.assertEqual(json.loads(rows[0]['arg'])['action'],'open')
        self.assertEqual(json.loads(rows[1]['arg'])['name'],'记录 2.txt')
        self.assertEqual((self.root/q).read_text(),'原文')

    def test_modes(self):
        for mode,q,kind in [('mkd','dir.v1','folder'),('mko','dir.v1/','folder'),('mko','demo.txt','file'),('mk','README','file')]:
            a=json.loads(self.rows(q,mode)[0]['arg'])
            self.assertEqual(a['kind'],kind)
            self.assertEqual(a['open'],mode=='mko')
        (self.root/'子目录').mkdir()
        self.assertTrue(any('autocomplete' in r for r in self.rows('./子')))

    def test_open_routing(self):
        with patch.object(f, 'run') as launch:
            launch.return_value.returncode=0
            for cmd, name in [('mk','empty.txt'),('mkd','dir')]:
                f.perform(json.loads(self.rows(name,cmd)[0]['arg']))
            launch.assert_not_called()
            for cmd, name in [('mko','my dir'),('mkdo','data.v1'),('mko','word.docx')]:
                arg=json.loads(self.rows(name,cmd)[0]['arg'])
                f.perform(arg)
                dest=self.root/name
                flags=['-b','com.apple.finder'] if cmd=='mkdo' or name=='my dir' else []
                launch.assert_called_with(['/usr/bin/open',*flags,str(dest)])
                self.assertEqual(dest.is_dir(),bool(flags))
