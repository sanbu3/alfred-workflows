# 王汪旺的 Alfred 工作流

所有工作流使用「王汪旺」分类。需要 macOS 和 Alfred Powerpack。点击名称下载对应安装包，双击导入。已有用户可在 Alfred 中选择更新并保留自定义设置。

| 工作流 | 入口与用法 |
| --- | --- |
| [随手记](https://github.com/sanbu3/alfred-workflows/releases/latest/download/reminders.alfredworkflow) | `rem` 查看今天和逾期任务，`rem 明天`、`rem 本周`、`rem 全部` 切换范围。搜索时已有提醒优先，`rem + 明天15:00 交报告 @科研` 直接预览新建。回车看详情，⌘↩ 完成，⌥↩ 改到明天 |
| [打开 DOI](https://github.com/sanbu3/alfred-workflows/releases/latest/download/doi.alfredworkflow) | `doi 10.1000/xyz` 或直接跟 DOI 链接，单独输入 `doi` 读取剪贴板 |
| [Finder 工具箱](https://github.com/sanbu3/alfred-workflows/releases/latest/download/finder.alfredworkflow) | `mk` 创建文件，`mkd` 创建文件夹，`mko` 创建并打开，`ter` 打开终端。[完整说明](finder/使用说明.txt) |
| [网页搜索联想](https://github.com/sanbu3/alfred-workflows/releases/latest/download/web.alfredworkflow) | `web 关键词` 或 ⌥⌘G。输入内容会发送给所选搜索引擎以获取建议 |
| [DropPoint 文件上架](https://github.com/sanbu3/alfred-workflows/releases/latest/download/droppoint.alfredworkflow) | 选中文件按 →，选择「添加到 DropPoint 文件架」。需要带上架命令的 DropPoint |
| [Xmind 快建](https://github.com/sanbu3/alfred-workflows/releases/latest/download/Xmind.alfredworkflow) | `xmind Desktop/组会` 在桌面搜索或创建导图 |

随手记支持 Apple 芯片和 macOS 14 及以上版本，首次使用需授权提醒事项，捕获网页还需允许 Safari 自动化。源码位于 reminders 目录，安装 Xcode 命令行工具后可用 `bash reminders/build.sh` 编译并本地签名。Finder 工具箱和网页搜索联想使用系统路径下的 Python 3。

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
