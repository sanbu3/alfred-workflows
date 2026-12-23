# 王汪旺的 Alfred 工作流

由 [王汪旺（@sanbu3）](https://github.com/sanbu3) 维护 · [反馈问题](https://github.com/sanbu3/alfred-workflows/issues) · [DropPoint for macOS](https://github.com/sanbu3/DropPoint-macOS)

所有工作流使用「王汪旺」分类。需要 macOS 和 Alfred Powerpack。表格中的下载链接指向最近发布的安装包，双击导入。已有用户可在 Alfred 中选择更新并保留自定义设置。

### 使用主分支的新功能

随手记 2.3.2 支持时间自动识别、直接创建和列表快捷操作，随手计时 2.1 增加三种音效和自动退出菜单栏。Finder 工具箱 1.4.1 增加了路径创建、常用格式选择和 `mkdo`，DropPoint 文件上架 1.1.0 支持指定新架位置。若发布包版本较早，在仓库根目录运行以下命令，再双击生成的工作流导入。

```sh
bash reminders/build.sh
(cd reminders && /usr/bin/zip -qr ../reminders-2.3.2.alfredworkflow info.plist icon.png RemindersHelper.app)
bash timer/build.sh
(cd finder && /usr/bin/zip -qr ../finder-1.4.1.alfredworkflow info.plist icon.png finder_tools.py templates 使用说明.txt)
(cd droppoint && /usr/bin/zip -q ../droppoint-1.1.0.alfredworkflow info.plist icon.png)
```

| 工作流 | 入口与用法 | 详细说明 |
| --- | --- | --- |
| [随手计时](https://github.com/sanbu3/alfred-workflows/releases/latest/download/timer.alfredworkflow) | `timer 25` 后台计时 25 分钟，到时全屏提醒 | [用法](#随手计时) |
| [随手记](https://github.com/sanbu3/alfred-workflows/releases/latest/download/reminders.alfredworkflow) | `rem` 显示一行输入提示，`rem 明天`、`rem 本周`、`rem 全部` 切换范围。搜索时已有提醒优先，`rem + 明天15:00 交报告 @科研` 直接预览新建。回车完成或恢复，⌘↩ 定位，⌥↩ 改到明天 | [用法](#随手记) |
| [打开 DOI](https://github.com/sanbu3/alfred-workflows/releases/latest/download/doi.alfredworkflow) | `doi 10.1000/xyz` 或直接跟 DOI 链接，单独输入 `doi` 读取剪贴板 | [用法](#打开-doi) |
| [Finder 工具箱](https://github.com/sanbu3/alfred-workflows/releases/latest/download/finder.alfredworkflow) | `mk` 创建文件，`mkd` 创建文件夹，`mko` 创建并打开，`ter` 打开终端。 | [用法](#finder-工具箱) |
| [网页搜索联想](https://github.com/sanbu3/alfred-workflows/releases/latest/download/web.alfredworkflow) | `web 关键词` 或 ⌥⌘G。输入内容会发送给所选搜索引擎以获取建议 | [用法](#网页搜索联想) |
| [DropPoint 文件上架](https://github.com/sanbu3/alfred-workflows/releases/latest/download/droppoint.alfredworkflow) | 选中文件按 →，选择「添加到 DropPoint 文件架」。需要带上架命令的 DropPoint | [用法](#droppoint-文件上架) |
| [Xmind 快建](https://github.com/sanbu3/alfred-workflows/releases/latest/download/Xmind.alfredworkflow) | `xmind Desktop/组会` 在桌面搜索或创建导图 | [用法](#xmind-快建) |

随手记支持 Apple 芯片和 macOS 14 及以上版本，首次使用需授权提醒事项，捕获网页还需允许 Safari 自动化。源码位于 reminders 目录，安装 Xcode 命令行工具后可用 `bash reminders/build.sh` 编译并本地签名。Finder 工具箱和网页搜索联想使用系统路径下的 Python 3。

## 随手计时

在 Alfred 输入 `timer 25 专注` 并回车。倒计时在后台运行，菜单栏显示剩余时间，只有到时才显示全屏提醒。

<img src="screenshots/timer.png" alt="在 Alfred 输入 timer 25 专注" width="640">

| 输入 | 效果 |
| --- | --- |
| `timer 25` | 25 分钟。纯数字默认按分钟计算 |
| `timer 30s 拉伸` | 30 秒后提醒拉伸 |
| `timer 5分钟 休息` | 5 分钟后提醒休息 |
| `timer 1h30m 阅读` | 1 小时 30 分钟后提醒阅读 |

也可以用 `timers`。时长范围为 1 秒到 7 天。重复输入可同时运行多个计时器，菜单栏显示最先到期的剩余时间。点击菜单栏计时器图标可暂停、继续或取消指定任务。最后一个计时结束或取消后，菜单栏图标自动消失。

设置成功、计时结束、取消成功均会播放不同的提示音。到时在各显示器上全屏显示任务名和时长。按 **Esc**、回车或点击「知道了」关闭已到时的提醒，其他计时继续运行。下图用 2 秒倒计时演示。

<img src="screenshots/alarm.jpg" alt="深色全屏到时提醒，显示休息一下、倒计时时长和知道了按钮" width="640">

安装包适用于 Apple 芯片 Mac，需 macOS 14 或更高版本。工作流内置计时程序，若已安装 `/Applications/随手计时.app` 则优先使用该版本。计时不依赖 Alfred 6 窗体。退出计时程序后无法及时提醒，重新启动时会检查保存的截止时间。已装同名关键词的 Timers 工作流时，可先停用它以免冲突。

从源码打包可在仓库根目录执行 `bash timer/build.sh`，安装包生成在 `timer/timer.alfredworkflow`。默认使用 macOS 的 Ping、Glass 和 Basso 系统音效。若有可使用的像素坊音效库，可通过以下命令将新任务、计时结束和拒绝访问三段 WAV 打包到本地安装包。

```sh
TIMER_SOUND_LIBRARY="/绝对路径/像素坊音效库" bash timer/build.sh
```

## 随手记

<img src="reminders/icon.png" width="72" alt="随手记图标">

**第一次使用**　输入 `rem 帮助` 查看示例。输入 `rem 明天15:00 买牛奶`，回车即可保存。未识别出时间时，选中 AI 候选按回车会自动识别并创建。按 ⌥↩ 可按本地结果直接创建。

<img src="screenshots/reminders.png" alt="输入 rem 帮助查看新建、搜索和白话识别示例" width="640">

### 用白话操作

1. 输入 `rem 明天下午三点提醒我开会`，选中「AI 识别并执行」按回车。也可用 `rem ai 下周五提醒我开会` 主动调用 DeepSeek。
2. AI 识别出创建任务时直接保存，并显示包含标题、清单和到期时间的通知。未说明时间时创建无日期提醒。
3. `rem ai 帮我查一下备注里有论文的任务` 会转为关键词搜索。需要完成、恢复或改期时，选中相应任务后使用列表快捷键。

### 配置 DeepSeek

打开 Alfred Preferences → Workflows → 随手记 → Configure Workflow，选择首页显示方式、填写 DeepSeek API Key 和模型，保存即可。模型默认使用 `deepseek-flash`。手填密钥会以明文保存在 Alfred 配置中。留空时沿用钥匙串（默认项目名 `local.wang.alfred.reminders`，账户 `deepseek`）。普通输入优先显示匹配的待办。无法在本地识别时间时，新建候选会使用 AI。

只有选中 AI 识别并按回车后，工作流才会把当前这句话和本地日期时间发给 DeepSeek，可能产生 API 费用。模型无法读取提醒事项列表。网络或密钥不可用时，可使用下方本地命令。

### 本地命令

首次输入 `rem 今天`，选中「授权访问提醒事项」并按回车。若之前拒绝过，可到「系统设置 → 隐私与安全性 → 提醒事项」重新授权。默认查询未完成事项，按到期时间排序。已完成事项按完成时间倒序排列。每次最多显示 60 条。

| 在 Alfred 中输入 | 用途 |
| --- | --- |
| `rem` | 默认只显示一行提示。可在工作流配置中改为显示今天和逾期任务 |
| `rem 今天` / `rem 逾期` | 前者包括今天和之前到期的事项，后者只看今天以前的事项 |
| `rem 明天` / `rem 本周` | 查看明天，或从今天到本周日到期的事项 |
| `rem 全部` | 查看所有未完成事项，包括没有日期的任务 |
| `rem 清单` / `rem lists` / `rem @` | 浏览清单。回车进入，Tab 补全，选择「返回清单」切换 |
| `rem @科研` | 按名称查找清单，唯一精确匹配时进入清单 |
| `rem 查 论文` | 只搜未完成任务的标题和备注。单独输入 `rem 查` 后可继续输入关键词 |
| `rem 已完成` / `rem 已完成 论文` | 浏览或筛选已完成任务，回车恢复 |
| `rem 17 号前交报告` | 按下一次出现的 17 日之前处理，到期日为 16 日，标题为「交报告」。支持「17号之前」「12 月 17 日前」等写法 |
| `rem + 2027-03-10 14:30 开会` | 指定完整日期和可选时间，回车保存 |
| `rem 论文` | 搜索标题、备注和清单名。已有任务排在前面，选择新建候选可添加同名任务 |
| `rem + 读论文` / `rem 新建 读论文` | 直接新建，回车自动识别，⌥↩ 按本地结果创建 |
| `rem 明天15:00 交报告 @科研` | 明天 15 点提醒，写入已有的「科研」清单 |
| `rem + 后天 整理数据` | 只设置到期日，使用默认清单 |

日期写在任务开头，支持今天、明天、后天。可紧接 24 小时时间，如 `今天 09:30`，指定时间时会添加闹钟。未识别出日期时可用 AI 处理，或按 ⌥↩ 直接创建无日期任务。清单名放在末尾，前面留空格，如 ` @科研`。指定的清单须可写且名称唯一。省略清单时，使用苹果提醒事项的默认清单。

**处理已有任务**　选中列表条目后，通过修饰键直接操作。

| 快捷键 | 操作 |
| --- | --- |
| ↩ | 完成或恢复 |
| ⌘↩ | 在提醒事项中定位当前待办 |
| ⌥↩ | 改到明天，保留原有时分 |
| ⇧↩ | 复制标题、备注和链接 |
| ⌃↩ | 打开关联的网页链接 |
| ⌘⌥↩ | 在 Alfred 输入框内修改标题 |
| ⌘⇧↩ | 在 Alfred 输入框内修改备注，输入 `-` 清空备注 |

**收藏 Safari 网页**　在 Safari 前台标签页打开 HTTP 或 HTTPS 网页，输入 `rem 网页`，回车保存标题和网址。也可用 `rem 网页 明天09:00 阅读原文 @科研` 自定日期、标题与清单。首次捕获需要允许自动化控制 Safari。在 Alfred 的 Workflows → 随手记中双击 Hotkey 节点，可为网页捕获绑定快捷键。

## 打开 DOI

<img src="screenshots/doi.png" alt="直接输入 DOI 编号" width="640">

输入命令后按回车，在默认浏览器访问 DOI。直接输入的参数优先，留空才读取剪贴板。

| 输入 | 用法 |
| --- | --- |
| `doi` | 先复制一个完整 DOI 或链接，再运行命令 |
| `doi 10.1038/nature12373` | 直接传入 DOI |
| `doi doi:10.1038/nature12373` | 接受带 DOI 前缀的文本 |
| `doi https://doi.org/10.1038/nature12373` | 接受 doi.org 或 dx.doi.org 链接 |

每次提供一个 DOI。整段参考文献、带查询参数或片段的链接可能无法识别。格式校验失败会静默退出，此时可复制 DOI 本身重试。

## Finder 工具箱

<img src="screenshots/finder.png" alt="在桌面目录打开终端" width="640">

默认使用最前面的 Finder 窗口所在目录。没有可用目录时使用桌面。首次使用可能需要在「系统设置 → 隐私与安全性 → 自动化」允许 Alfred 控制 Finder。

### 创建和打开

| 输入 | 回车后的操作 |
| --- | --- |
| `mk` / `mk 组会记录` | 直接选常用格式，或为指定名称选择后缀 |
| `mk 桌面/组会/记录.docx` | 在桌面下创建，自动补齐缺失目录 |
| `mk ./资料/笔记.md` | 相对 Finder 窗口创建，支持 ../、~/、绝对路径和 Tab 补全 |
| `mk ~/Documents :: 年度计划.xlsx` | 指定目录和文件名 |
| `mk 在桌面新建一个叫组会记录的Word文档` | 本地解析为桌面的组会记录.docx |
| `mk Excel 数据` / `mk 开题 PPT` | 快速指定格式 |
| `mk -- Word 计划` | 按字面名称创建 |
| `mk 笔记.md` / `mk README` | 创建文件，即使没有扩展名也按文件处理 |
| `mkd 实验数据` / `mkd data.v1` | 创建文件夹，名称可以带点 |
| `mkdo 数据.v1` | 始终创建目录并用访达打开 |
| `mko 实验数据` | 创建目录并用访达打开 |
| `mko 记录.pdf` / `mko记录.pdf` | 创建文件并用默认应用打开 |
| `mko data.v1/` | 用末尾斜杠明确指定文件夹 |
| `ter` / `ter ~/Documents` | 在当前或指定目录打开新的系统终端会话，⌘↩ 改在桌面打开 |

创建时，⌘↩ 将目标改为桌面，⌥↩ 创建后在 Finder 定位。已有同名项目时可直接打开或定位，工作流会避免覆盖。名称支持中文、空格、引号和 Shell 字符，前后空格会去掉。同名时还可以选择自动编号。Xmind 中心主题取文件名，CSV 使用 UTF-8 BOM。

PDF、DOCX、XLSX、PPTX 和 RTF 使用空白模板。JSON、XML 和 HTML 自带初始内容。文本和代码文件从空白开始。其余格式可能只生成零字节占位文件，创建前请留意预览提示。

### 按名称搜索文件和文件夹

| 输入 | 搜索范围 |
| --- | --- |
| `ss 论文` | 当前目录及子目录中名称包含「论文」的项目，忽略大小写 |
| `ss *.pdf` | 按通配符匹配名称，支持 `*`、`?`、`[abc]` |
| `ss -d 实验` / `ss -f *.csv` | 只找文件夹或只找文件 |
| `ss --here *.pdf` | 只搜当前层 |
| `ss --all *.pdf` | 包括隐藏项目 |
| `ss -- -草稿` | 搜索以短横线开头的关键词 |
| `ss ~/Documents :: -f --here *.pdf` | 用 `::` 指定目录并组合选项。目录可含空格，使用绝对路径或以 `~/` 开头 |

选中结果后，↩ 打开，⌥↩ 定位，⌘C 复制完整路径，⇧ 或 ⌘Y 快速预览。一次搜索会固定起始目录，切换 Finder 窗口后退出 Alfred 再输入 `ss` 即可刷新。

搜索只匹配名称，跳过符号链接指向的子目录和应用包内部。单次最多显示 200 个结果、扫描 50000 项或运行约 1.5 秒。遇到限制时可指定更小的目录或使用 `--here`。

## 网页搜索联想

<img src="screenshots/web.png" alt="通过 Bing 获取 macOS 搜索建议" width="640">

在 Alfred 主框输入以下命令。也可按 ⌥⌘G 直接进入搜索，此时省略开头的 `web `，例如直接输入 `bd 牧草`。

| 输入 | 搜索引擎 |
| --- | --- |
| `web 牧草` | Google 和 Bing |
| `web google 牧草` | Google |
| `web bing 牧草` | Bing |
| `web bd 牧草` | 百度 |
| `web ddg 牧草` | DuckDuckGo |

按 ↑ 或 ↓ 选择原词或联想词，Tab 补全后继续编辑，↩ 在浏览器搜索。输入时会把关键词发送给所选引擎以获取建议。没有联想时仍可选原词搜索。

## DropPoint 文件上架

新文件架默认在主屏右上角。打开 Alfred 的「DropPoint 文件上架」→ Configure Workflow，选择左上角、右上角、左下角、右下角或跟随鼠标。多选文件会一起放到同一个新架。运行 `/Applications/DropPoint.app/Contents/Resources/droppoint add --help` 确认已支持 `--position`。

<img src="screenshots/droppoint.png" alt="在文件操作菜单中筛选添加到 DropPoint 文件架" width="640">

需要将带有上架命令的 DropPoint 安装到 `/Applications/DropPoint.app`。工作流调用应用内的 `Contents/Resources/droppoint`。

1. 在 Alfred 找到一个本地文件、文件夹或应用包。批量上架时先用 Alfred 的文件缓冲区选好多个项目。
2. 按 → 打开文件操作菜单，选择「添加到 DropPoint 文件架」。
3. 按回车。每次操作会新建一个文件架，所选项目放在同一个架子里。

若提示上架失败，可在 Alfred 的 Workflows 中选择「DropPoint 文件上架」，按 ⌘D 打开调试器，再执行一次查看错误。

## Xmind 快建

<img src="screenshots/xmind.png" alt="在桌面新建项目计划导图" width="640">

在 Alfred 里查找本地思维导图，或用关键词创建一张可编辑的导图。

[下载安装包](https://github.com/sanbu3/alfred-workflows/releases/latest/download/Xmind.alfredworkflow)，双击导入 Alfred。需要 macOS、Alfred Powerpack、Xmind 和系统 Ruby。已在 Alfred 6 上测试。

| 输入 | 操作 |
| --- | --- |
| `xmind 草业` | 搜索 Spotlight 收录的导图和默认保存目录，同时匹配文件名、主题、备注和标签 |
| `xmind Desktop/` | 列出桌面这一层的导图 |
| `xmind Desktop/组会` | 在桌面搜索，或在桌面创建组会导图 |
| `xmind Documents/课题/进展` | 在文稿下的课题目录搜索或新建，创建时补齐缺失目录 |

文件名完全匹配优先，其次是前缀、包含关键词的文件名和内容匹配。列表末尾可选新建，没有匹配时只显示新建。新图以输入的文件名为中心主题，同名文件自动增加 `(2)`、`(3)` 等编号。可省略 `.xmind` 扩展名。

指定目录时仅搜索该层。相对路径从用户主目录开始，也支持 `~/` 和绝对路径。选中结果按回车打开，选新建时自动避开重名。默认目录由工作流变量 `xmind_folder` 控制，初始值为 `~/Documents/Xmind`。

内容搜索读取可访问的 Xmind JSON 和旧版 XML 文本，在 Alfred 本地缓存目录存储提取的文字。加密文件和图片中的文字无法检索。空白模板由 [xmind-generator](https://github.com/xmindltd/xmind-generator) 生成。Xmind 图标归原权利人所有。

从源码打包可在 xmind 目录执行 `zip -r ../Xmind.alfredworkflow info.plist workflow.rb icon.png template`。
