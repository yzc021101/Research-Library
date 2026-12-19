# 更新记录

[下载最新版](https://github.com/yzc021101/Research-Library/releases/latest)。安装方法和自动更新遇到限流时的处理方式见 [README](README.md#更新与卸载)。

## [v0.6.15](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.15) · 中英文界面

Mac 和 Windows 都可以在首次引导或「设置 → 通用 → 界面语言」中切换语言。切到英文后，MCP 配置步骤和复制给 AI 的验证提示词也会换成英文。原文、文件名和已有连接保持不变。

**English interface** — Choose English in the setup guide or under Settings → General → Language on Mac and Windows. The app remembers your choice, including the language of the MCP setup instructions and test prompt. Document text, file names and existing connections stay unchanged.

## [v0.6.14](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.14) · 在 Excel 模型里查指标

想找一家公司的 2027 年总收入，过去要先打开模型，认出利润表，再找年份对应的列。现在可以在检索页或 MCP 里指定公司、指标和年份。如果库里有多家券商的模型，可以先挑一份。结果会列出工作表和单元格，方便核对总收入、分部收入以及单位。

这项功能在 Mac 和 Windows 上都默认关闭。要试用，请在设置中开启「财务模型指标检索」。它读取 XLSX 和旧版 XLS 已保存的值。遇到说不清的财年或指标定义，结果会提示回原表核对。

## [v0.6.13](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.13) · 按文件名找访谈，长篇年报少做一次 OCR

记得访谈的文件名时，可以直接搜全名，带扩展名也行。文件名里的下划线和空格都能匹配，原文件会优先出现。

有些年报每页都有一张背景图，以前会让整份 PDF 反复做文字识别。现在会先看页面已有的文字，只识别仍需要 OCR 的区域。MCP 接入页也加了一段可复制的使用建议。顶部临时消息显示 10 秒后自动收起。

## [v0.6.12](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.12) · 边建索引边查资料

大文件夹第一次导入时，可以先查已经入库的文件，结果会提示哪些资料还没处理完。平时同步会跳过未变化的文件，重新解析时也会复用相同段落的向量。解析和 OCR 的并行数量会参考机器的 CPU 和可用内存。

空白文件现在记为「已跳过」。Excel 里本来就有的公式错误会保留，其他单元格照常入库。PPT 的标题优先用文件名，PDF 里可识别的重复使用声明也会与正文分开。首次打开 App 时可以分别选择是否安装 MiniLM 和 OCR。

从 0.6.11 或更早版本升级后，请在 AI 客户端重新连接一次 MCP。Windows 用户还需从新版「MCP 接入」页重新复制配置。这也适用于遇到 `unknown encoding: idna` 的旧连接。

## [v0.6.11](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.11) · Excel 先显示算好的数，导入不完整也能重试

查带公式的表格时，默认显示 Excel 上次保存的计算结果，并尽量沿用百分比、金额和日期格式。没有保存结果或遇到原表错误值时，这一版会标出单元格，提示部分入库。

补上了 Word 文本框和部分 PPT 图形里漏掉的文字，跳过 Office 生成的空白占位图。未完整入库的文件可以单独或批量重试。升级后第一次同步会重读受影响的文档。

Windows 设置改成一个按用途分组的页面。通过控制面板卸载时，会清理程序、快捷方式和对应登录项，保留独立资料库及原件。

## [v0.6.10](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.10) · 修复一类 PPT 导入失败，重启后找得到更新包

有些 PPTX 占位框里有文字，却没写位置或尺寸。以前遇到这种框，整份演示文稿都可能导入失败。现在可以继续读里面的文字、表格、图表和备注。

已经下载并校验的更新包会在重启后保留，离线打开 App 也能找到安装入口。上一次安装失败时，可以用同一个包再试。

## [v0.6.9](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.9) · Windows 有了安装向导，失败文件可以重试

Windows 多了 `setup.exe`，安装时可分别勾选开始菜单和桌面快捷方式，之后可从系统设置卸载。便携版仍提供 ZIP。

Mac 和 Windows 下载更新时都能看到已下载大小、总大小以及当前处于下载、校验还是安装。导入失败的文件可以逐份重试，也可以一次重试全部。向量模型空闲五分钟后释放内存。Windows 标题栏简化为「投研纵览」。

## [v0.6.8](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.8) · 读取大表格和超长扫描页

以前有些 Excel 只有几万格数据，却因为大片空白行列提前触发读取上限。现在按有内容的单元格计数，默认最多 200 万格，打开「大文件模式」可读到 500 万格。达到上限会保留已经读到的内容，并标出停止位置。

扩展名是 `.xls` 的文件会按实际内容识别，包括 XLSX、HTML 和 XML 表格。扫描页过大时会降低识别分辨率，特别长的页面会分块做 OCR。内嵌 WMF、EMF 图片需要可选的 Office 转换组件。两端用同一批 26 份曾经报错的文件验证了导入、检索和原文回读。

## [v0.6.7](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.7) · 修复 Windows 更新时偶发的文件占用报错

Windows 界面读取进度时，偶尔会让后台写入失败，打断下载。现在遇到短暂占用会自动重试。安装助手也能正确处理旧进程刚好退出的情况。

旧版如果卡在这两个步骤，先退出 App，再完整解压本版 ZIP，保留原资料库目录。已打开的 AI 客户端可能需要重新连接 MCP。

## [v0.6.6](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.6) · 先看到导入失败的文件

入库记录现在先列出失败文件并展开原因，成功记录默认收起。MCP 接入向导缩短了说明文字，验证用的提示词可以单独选中复制。

Mac 安装包改用独立 Python 环境，工具栏调整了同步进度的显示。Windows 用户如果用的是 0.6.4 或更老的版本，请手动安装一次完整 ZIP。

## [v0.6.5](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.5) · 修复 Windows 从应用内安装更新的问题

修正了 Windows 后台安装程序的启动参数。Windows 0.6.4 及更早版本需要手动下载完整 ZIP 安装一次，之后就能在 App 里更新。Mac 0.6.4 可以直接从设置升级，0.6.3 及更早版本需手动安装。

自动更新默认关闭。开启后每天检查和下载，安装前由你选择何时重启。升级时请预留至少 5 GB，并保留现有资料库目录。

## [v0.6.4](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.4) · 设置里可以检查更新

Mac 和 Windows 的设置里加入了「软件更新」。可以手动检查，也可以开启每天自动检查和下载，安装前会请你确认重启。更新会校验安装包，保留已有索引、模型和 MCP 配置。

**这个版本的 Windows 更新助手有启动问题。** Windows 用户请手动下载 [0.6.5 的完整 ZIP](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.5) 或安装最新版。Mac 0.6.4 可以从 App 内升级。

## [v0.6.3](https://github.com/yzc021101/Research-Library/releases/tag/v0.6.3) · 下载安装到本机，连接常用的 AI 工具

Mac 下载 DMG，Windows 下载 ZIP 并完整解压。基础包里已经有 Python 和文档解析工具，可以先加一个文件夹试试关键词搜索，再用首次引导把 MCP 配置复制到 Codex、WorkBuddy 或 Claude Code。

只有要识别扫描件、转换旧版 Office 或做语义检索时，才需要安装对应组件。发布页里还有第三方软件的源码附件，用于提供许可证要求的对应源码，安装 App 时无需一起下载。
