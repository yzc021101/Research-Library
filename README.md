[<kbd>中文</kbd>](#投研纵览)　[<kbd>English</kbd>](#research-library)

# 投研纵览

做投研时，我经常记得某个数字出自一份访谈，却想不起文件名。手上只有几份材料，拖进聊天框就能问。文件夹里攒了上百份年报、纪要和模型以后，光是挑出该传哪几份，就要花不少时间。

投研纵览可以在 Mac 和 Windows 上搜索这些本地文件。选好文件夹，就能在 App 里查原文，也可以让 Codex、Claude Code 或 WorkBuddy 通过 MCP 帮你找。比如问「我存的访谈里，管理层是怎么解释毛利率下降的？」客户端可以找出相关段落，带回文件名和页码，你再点开核对。平时往文件夹里加新资料或修改旧稿，开启自动同步后就会更新索引。论文、工作笔记也可以用同样的方法查。

**[下载安装包](https://github.com/yzc021101/Research-Library/releases/latest)** · [各版更新](CHANGELOG.md) · [反馈问题](https://github.com/yzc021101/Research-Library/issues)

## 它怎么找，为什么会快一些？

第一次选好文件夹后，投研纵览会在本机把文档拆成小段，记下每段出自哪个文件、在什么位置，再建一份关键词索引。如果装了向量模型，它还会把每段话的意思表示成一组数字，也就是向量。

拿上面那个毛利率的问题来说。搜「毛利率下降」，关键词检索能找到直接用了这几个字的段落。可管理层在访谈里也可能只说了一句「原材料涨价了，这部分成本没能转嫁给客户」。用同一个模型把问题也转成向量，就有机会找到这类说法。混合检索会把两边的结果合起来排序。

第一次建索引要花些时间，省下的是以后每次提问时找材料的工夫。比如你接着想查「去年原材料涨价时，公司提过调价吗？」投研纵览就能复用同一份索引，把最相关的几段原文和出处交给 AI。相比每次手动挑文件、上传长文让 AI 从头读，这样通常更快，也少占用对话的上下文。资料越多、查得越频繁，越能感受到这个差别。

## 第一次使用

首次打开时，可以在引导页右上角（Mac）或第一步顶部（Windows）选择语言。之后也可以在「设置 → 通用 → 界面语言」里切换简体中文、English 或跟随系统。切换后立即生效，原文件和索引保持不变。

1. **安装。** Apple Silicon Mac（macOS 14 或更高版本）下载 DMG，把「投研纵览」拖到「应用程序」。Windows 11 下载 x64 的 `setup.exe`，安装时可以勾选开始菜单和桌面快捷方式。Windows 11 ARM 可以通过系统的 x64 兼容环境运行。便携版请完整解压 ZIP 后再打开。
2. **选一个资料文件夹。** 基础包自带 Python 和解析工具。先用关键词搜一份熟悉的文件就行。想用中文问题找意思相近的中英文段落，可以在引导里下载多语言 MiniLM。扫描件或 Office 截图里的文字需要另装 OCR。两个组件都可以以后再装。
3. **接入常用的 AI 工具。** 打开「MCP 接入」，选客户端，复制配置并按页面说明粘贴。本机连接无需填写 URL 或密钥。连接后试问「找一下我本地保存的某某访谈」，或调用 `library_status` 查看连接状态。移动 App 后请重新复制配置。

如果客户端很少主动查本地资料，接入页提供了一段可以复制的「使用建议」。按需加到 [Codex 的项目指令](https://developers.openai.com/learn/docs-mcp)、[Claude Code 的 CLAUDE.md](https://code.claude.com/docs/en/memory) 或 [WorkBuddy 的项目指令](https://www.codebuddy.cn/docs/workbuddy/From-Beginner-to-Expert-Guide/Function-Description/Project)，再开一个对话试试。

## 能搜哪些资料

| 文件 | 能查到什么 |
| --- | --- |
| PDF | 查正文、按页回看。扫描页和图片中的文字可用 OCR 识别。 |
| Word、PowerPoint | 查 DOCX、PPTX 中的文字和表格。旧版 DOC、PPT 可在设置里安装 Office 转换组件后读取。 |
| Excel | 查 XLSX 中的表格和已保存的公式结果。旧版 XLS 可安装转换组件后导入。若工作簿没有保存计算结果，请在 Excel 里重算、保存，再同步。 |
| Markdown、TXT、RTF、CSV、TSV | 直接检索文本或表格内容。 |

Excel 里的公式和宏不会在导入时运行。原表已有的 `#REF!` 等错误会保留，其他单元格仍可检索。大表默认读取最多 200 万个有内容的单元格，在设置里打开「大文件模式」可提高到 500 万个。文件只读了一部分时，入库记录会列出原因和位置，可以单独重试或批量重试。建索引期间，已经入库的资料可以照常查。

**查财务模型里的具体数字**是 0.6.14 加入的实验功能，默认关闭。在设置中开启「财务模型指标检索」后，可以用公司、指标和年份查 Excel。比如想找某家公司的 2027 年总收入，手头又有几家券商的预测，可以先选模型，再看返回的工作表、单元格和保存值。总收入和分部收入分开查。年份、单位或指标定义拿不准时，结果会标出来，方便回原表判断。

## 更新与卸载

「设置 → 软件更新」可以检查新版。自动更新默认关闭。开启后每天检查并下载，何时安装、重启由你决定。更新前请预留 5 GB 空间。

**自动更新依赖 GitHub，目前有时会被限流。** 在中国大陆，访问 GitHub 可能需要代理，下载也可能较慢。检查或下载一直卡住时，可以直接[下载最新版](https://github.com/yzc021101/Research-Library/releases/latest)。退出 App，Mac 用 DMG 替换旧应用，Windows 把安装程序装到原位置，保留原资料库目录即可。

从 0.6.11 或更早的版本升级后，请在 AI 客户端重新连接一次 MCP。Windows 用户还需要从新版「MCP 接入」页重新复制配置。

Windows 安装版可以从「已安装的应用」或控制面板卸载。如果提示文件被占用，先断开 AI 客户端的 MCP 连接。Windows 便携版可删除解压目录，Mac 可删除 App。卸载后个人资料库和来源文件会保留。

## 资料存在哪里

默认只关联来源文件，原件留在你选的文件夹里。索引、设置、日志、模型和按需保留的快照放在以下目录：

- macOS：`~/Library/Application Support/research_library`
- Windows：`%LOCALAPPDATA%\research_library`

建索引和搜索在本机完成。通过 MCP 提问时，命中的原文片段会交给你使用的 AI 客户端，成为那次对话的一部分。处理内部资料时，请留意客户端的数据使用规则。

## 安装包与源码

安装包未经 Apple Developer ID 公证或 Windows 商业代码签名。请从本仓库下载，用发布页的 `SHA256SUMS.txt` 核对文件，按系统正常提示安装。Windows 如果缺少 Visual C++ 运行库，App 会从微软官网下载并校验签名，再由你确认安装。

项目使用 [AGPL-3.0-only](LICENSE)，自有前端附有[平台链接额外许可](PLATFORM-LINKING-PERMISSION.txt)。每个发行标签对应当版源码。[构建说明](BUILDING.md)和[第三方组件许可及源码](THIRD_PARTY_NOTICES)供自行编译和分发时查阅。

我平时主要拿它查投研资料，也想知道它在其他文件上用起来怎么样。如果遇到明明有原文却搜不到、数字读错，或安装卡在哪一步，欢迎到 [Issues](https://github.com/yzc021101/Research-Library/issues) 留下系统版本、文件类型和复现步骤。用示例描述就好，内部材料不用上传。

---

# Research Library

When I’m researching a company, I often remember a figure from an interview but can’t recall the name of the file. If I have a few documents, I can drag them into a chat and ask my question. Once I’ve collected hundreds of annual reports, meeting notes and financial models, just deciding which files to attach takes time.

Research Library lets you search those files on your Mac or Windows PC. Choose a folder, then look up a passage in the app or let Codex, Claude Code or WorkBuddy search it through the Model Context Protocol (MCP). Try asking, “In the interviews I saved, how did management explain the drop in gross margin?” Your AI client can pull up relevant passages with file names and page numbers so you can check the originals. Turn on automatic sync to keep the index up to date as you add files or edit drafts. You can search papers and work notes the same way.

**[Download for Mac or Windows](https://github.com/yzc021101/Research-Library/releases/latest)** · [Release history](CHANGELOG.md) · [Report an issue](https://github.com/yzc021101/Research-Library/issues)

## How does search work, and where does it save time?

When you first select a folder, Research Library splits the documents into short passages, records where each one came from and builds a keyword index on your computer. If you’ve installed an embedding model, it also represents the meaning of each passage as a list of numbers called a vector.

Take the gross margin question above. A keyword search for “drop in gross margin” can find passages that use those words. In an interview, though, management might simply have said, “Raw material prices went up, and we couldn’t pass the extra cost on to customers.” The same model turns your question into a vector so a search can pick up related passages like this one. Hybrid search combines the keyword and semantic rankings.

Building the index takes time up front. The savings come each time you ask another question. Say you follow up with “Did the company discuss raising prices when raw material costs went up last year?” Research Library reuses the index and sends your AI client a few relevant passages along with their sources. That’s usually quicker than picking files by hand and uploading long documents for the AI to read each time. It also leaves more room in the conversation for follow-up questions. The larger your collection and the more often you search it, the more time you save.

## Getting started

Choose your language in the setup guide, at the top right on Mac or at the top of the first step on Windows. You can switch between English, Simplified Chinese and the system default anytime in **Settings → General → Language**. The change takes effect immediately and leaves your files and index intact.

1. **Install the app.** On an Apple silicon Mac running macOS 14 or later, download the DMG and drag 投研纵览 into Applications. On Windows 11, download the x64 `setup.exe`. You can choose whether to add Start menu and desktop shortcuts during setup. Windows 11 on Arm can run the x64 version through emulation. If you prefer the portable version, extract the entire ZIP before opening the app.
2. **Choose a folder.** The app comes with Python and the tools it needs to read your files. Start with a keyword search for a document you know well. To ask a question in Chinese and find related passages in both Chinese and English, download multilingual MiniLM during setup. To read text in scanned pages or screenshots embedded in Office files, install the optical character recognition (OCR) component. You can add either component later.
3. **Connect your AI client.** Open MCP setup, select your client and follow the instructions to copy the configuration into it. Local connections require no URL or API key. Try asking, “Find the interview with [name] I saved on my computer,” or run `library_status` to check the connection. If you move the app, copy the configuration again.

If your AI client rarely searches your files on its own, the MCP Setup page has suggested instructions you can copy. Add the relevant parts to your [Codex project instructions](https://developers.openai.com/learn/docs-mcp), [Claude Code’s CLAUDE.md](https://code.claude.com/docs/en/memory) or [WorkBuddy project instructions](https://www.codebuddy.cn/docs/workbuddy/From-Beginner-to-Expert-Guide/Function-Description/Project), then try again in a new chat.

## What can I search?

| File type | What you can search |
| --- | --- |
| PDF | Search the text and go back to the original page. OCR can read scanned pages and text in images. |
| Word and PowerPoint | Search text and tables in DOCX and PPTX files. For older DOC and PPT files, install the Office converter in Settings. |
| Excel | Search tables and saved formula results in XLSX files. The Office converter also lets you import older XLS files. If a workbook has no saved results, recalculate it in Excel, save it and sync again. |
| Markdown, TXT, RTF, CSV and TSV | Search the text or table contents directly. |

Research Library reads Excel files without running formulas or macros. Errors such as `#REF!` stay visible, and you can still search the other cells. By default, the app reads up to 2 million nonempty cells per workbook. **Large spreadsheets** in Settings raises that limit to 5 million. If only part of a file was imported, the import history shows where the problem occurred and why. You can retry files individually or in batches. While indexing continues, you can search documents that have already been indexed.

**Financial model lookup** is an experimental feature introduced in 0.6.14. It’s off by default. Turn on **Financial model lookup** in Settings to search Excel models by company, metric and year. For example, if you want a company’s projected total revenue for 2027 and have estimates from several brokers, choose a model first. The result shows the worksheet, cell reference and saved value. You can look up total revenue and segment revenue separately. If the year, unit or definition of a metric is unclear, the app flags it so you can check the original worksheet.

## Updates and uninstallation

Go to Settings → Software updates to check for a new version. Automatic updates are off by default. If you turn them on, the app checks daily and downloads available updates. You choose when to install and restart. Allow 5 GB of free space before updating.

**Automatic updates rely on GitHub, which sometimes limits requests.** In mainland China, you may need a proxy to reach GitHub, and downloads can be slow. If an update check or download stalls, [download the latest release](https://github.com/yzc021101/Research-Library/releases/latest) and quit the app. On a Mac, use the DMG to replace the old app. On Windows, run the installer and choose the existing install location. Keep your library folder in place.

If you’re upgrading from 0.6.11 or earlier, reconnect to the MCP server once in your AI client. On Windows, also copy the configuration again from the new version’s MCP Setup page.

On Windows, uninstall the app from Installed apps or Control Panel. If Windows says a file is in use, disconnect your AI client from the MCP server first. To remove the portable Windows version, delete the folder you extracted. On a Mac, delete the app. Your personal library and source files stay on your computer.

## Where is my data stored?

By default, Research Library links to the original files in the folders you selected. It stores the index, settings, logs, models and any optional snapshots in the following locations.

- macOS — `~/Library/Application Support/research_library`
- Windows — `%LOCALAPPDATA%\research_library`

Indexing and search run on your computer. When you ask a question through MCP, the passages returned to your AI client become part of that conversation. If you work with internal documents, check how your client handles that data.

## Downloads and source code

The Mac app hasn’t been notarized by Apple, and the Windows installer doesn’t carry a commercial code signature. Download the files from this repository, verify them against `SHA256SUMS.txt` on the release page and follow the usual installation prompts. If the Visual C++ runtime is missing on Windows, the app downloads it from Microsoft, verifies the signature and asks you to confirm installation.

Research Library is licensed under [AGPL-3.0-only](LICENSE), with [additional permission for platform linking](PLATFORM-LINKING-PERMISSION.txt) for the project’s native front ends. Each release tag points to the source code for that version. If you’re building or redistributing the app, see the [build instructions](BUILDING.md) and [third-party licenses and source code](THIRD_PARTY_NOTICES).

I mostly use Research Library for investment research, and I’d like to hear how it works with other kinds of files. If a search misses a passage you know is there, a number comes through incorrectly or installation gets stuck, please [open an issue](https://github.com/yzc021101/Research-Library/issues) with your operating system version, the file type and steps to reproduce the problem. A made-up example is fine. Please keep internal documents private.
