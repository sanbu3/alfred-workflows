# 王汪旺的 Alfred 工作流

## Xmind 快建

在 Alfred 里查找本地思维导图，或用关键词创建一张可编辑的导图。

[下载安装包](https://github.com/sanbu3/alfred-workflows/releases/latest/download/Xmind.alfredworkflow)，双击导入 Alfred。需要 macOS、Alfred Powerpack、Xmind 和系统 Ruby。已在 Alfred 6 上测试。

| 输入 | 操作 |
| --- | --- |
| `xmind 草业` | 搜索 Spotlight 收录的导图和默认保存目录，同时匹配文件名、主题、备注和标签 |
| `xmind Desktop/` | 列出桌面这一层的导图 |
| `xmind Desktop/组会` | 在桌面搜索，或在桌面创建组会导图 |
| `xmind Documents/课题/进展` | 在文稿下的课题目录搜索或新建，创建时补齐缺失目录 |

相对路径从用户主目录开始，也支持 `~/` 和绝对路径。选中结果按回车打开，选新建时自动避开重名。默认目录由工作流变量 `xmind_folder` 控制，初始值为 `~/Documents/Xmind`。

内容搜索读取可访问的 Xmind JSON 和旧版 XML 文本，在 Alfred 本地缓存目录存储提取的文字。加密文件和图片中的文字无法检索。空白模板由 [xmind-generator](https://github.com/xmindltd/xmind-generator) 生成。Xmind 图标归原权利人所有。

从源码打包可在 xmind 目录执行 `zip -r ../Xmind.alfredworkflow info.plist workflow.rb icon.png template`。
