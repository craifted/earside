<p align="center">
  <img src="docs/images/icon.png" width="112" alt="耳边词图标">
</p>

<h1 align="center">耳边词 · Earside</h1>

<p align="center">
  <b>AI 帮你挑出值得学的词，耳机一戴就读给你听。</b><br>
  给想学好英语、却总是静不下心背单词的人做的 iPhone 应用。
</p>

<p align="center"><a href="README.md">English</a> · <b>简体中文</b></p>

<p align="center">
  <img alt="iOS 17 或更高版本" src="https://img.shields.io/badge/iOS-17%2B-2E5D4A">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-806332">
  <a href="LICENSE"><img alt="MIT 许可证" src="https://img.shields.io/badge/license-MIT-2A3C5C"></a>
</p>

<p align="center">
  <img src="docs/images/library.png" width="24%" alt="词库：来源、搜索和收藏">
  <img src="docs/images/words.png" width="24%" alt="单词列表，带中文意思和例句">
  <img src="docs/images/listen.png" width="24%" alt="正在逐个字母拼读 lethargic">
  <img src="docs/images/settings.png" width="24%" alt="设置：自动播放、朗读内容和时长">
</p>

把 PDF、文章或 YouTube 链接交给耳边词，它会挑出你可能不认识的单词和表达。连上耳机，它就读给你听：

> **lethargic** → *L, E, T, H, A, R, G, I, C* → 昏睡的，无生气的 → *"I felt sleepy in the lethargic air of Sunday afternoon."*

## ✨ 懂你水平的 AI

<p align="center">
  <img src="docs/images/ai-service.png" width="30%" alt="选择 AI 服务：Claude、ChatGPT、DeepSeek、通义千问等">
  <img src="docs/images/ai-quiz.png" width="30%" alt="水平测试：rugged 在句子里是什么意思">
  <img src="docs/images/ai-result.png" width="30%" alt="测试结果：CET-6+，约 6400 词">
</p>

- **测出你的水平。** 20 道题，答对变难，答错变简单。答完后，AI 会估算你的词汇量，并告诉你接下来该补什么。
- **挑适合你的词。** AI 会通读你的材料，按你的水平选单词和表达，而不是只挑生僻词。
- **给出贴合原文的意思。** 你看到的是这个词“在这句话里”的意思，不是一长串词典释义。
- **用你喜欢的 AI。** 支持 **Claude、ChatGPT、DeepSeek、通义千问**，也支持 Kimi、智谱 GLM 等兼容 OpenAI 接口的服务。用你自己的 API key 就行。

[三步开启 AI](#2-开启-ai)。没有 key 也没关系，其他功能照常使用，单词由内置词典来挑。

<sub>测试截图里是示例内容。AI 功能刚推出，与各家服务的实际连接还在测试中。如果你用的服务连不上，欢迎[提交 issue](https://github.com/craifted/earside/issues)。</sub>

## 为什么用它

- **学的是你自己的材料。** 单词来自你读过、看过的内容，不是别人编好的词表。
- **不用专门抽时间。** 通勤路上自动播放，每次 10、20 或 30 分钟。
- **难度合适。** 可以让 AI 测，也可以自己选四级、六级、雅思或 GRE。
- **离线也能用。** 不用 AI 时，挑词在手机上完成，内置词典有 4.1 万个带例句的词条。

## 安装

耳边词没有上架 App Store，需要用 Mac 上的 Xcode（免费）安装到手机。

**你需要：** 一台 Mac、一部 iOS 17 或更高版本的 iPhone、一根数据线，以及一个 Apple 账户（Apple ID）。

1. **安装 Xcode。** 在 Mac 的 App Store 里下载，打开一次，让它装好 iOS 支持。
2. **下载耳边词。** 点本页上方的 **Code › Download ZIP** 并解压，或者运行：

   ```bash
   git clone https://github.com/craifted/earside.git
   ```

3. **打开** `Earside.xcodeproj`。
4. **登录 Apple 账户：** **Xcode › Settings › Accounts**。
5. **选择团队。** 点左侧栏蓝色的 **Earside** 项目，再点 **Earside** target › **Signing & Capabilities** › **Team**，选你自己。
6. **连接 iPhone，** 解锁并点“信任”。如果系统要求开发者模式，请在 **设置 › 隐私与安全性 › 开发者模式** 里打开，手机会重启一次。
7. 在 Xcode 窗口顶部选中你的 iPhone，**点 ▶ 运行**。
8. **只有第一次需要：** 如果手机提示“不受信任的开发者”，请到 **设置 › 通用 › VPN 与设备管理**，点你的 Apple 账户，再点“信任”。

> [!NOTE]
> 用免费的 Apple 账户安装，7 天后应用会打不开。重新连上手机，再点一次运行即可，单词不会丢。付费的 Apple 开发者账户可以用一年。

只想先看看？第 7 步选任意一个 iPhone 模拟器就行，不需要手机，也不需要选团队。

## 使用指南

应用界面是英文的，下面的按钮名称保留英文，方便你对照。

### 1. 添加学习材料

在 **Library**（词库）点 **+**，选择一种：

| 来源 | 说明 |
| --- | --- |
| **PDF file** | 没有密码的 PDF。扫描件会在手机上识别文字。 |
| **Paste text** | 粘贴文字，最多 50,000 个字符。 |
| **Video link** | 有英文字幕的 YouTube 视频，或 `.srt`、`.vtt` 字幕文件的直接链接。 |

选好水平，点 **Find words**（找单词）。

### 2. 开启 AI

1. **申请 API key。** 到你想用的服务网站上创建：

   | 服务 | 申请地址 |
   | --- | --- |
   | Claude | [platform.claude.com](https://platform.claude.com) |
   | ChatGPT | [platform.openai.com](https://platform.openai.com) |
   | DeepSeek | [platform.deepseek.com](https://platform.deepseek.com) |
   | 通义千问 | [阿里云百炼](https://bailian.console.aliyun.com) |

2. **连接服务。** 打开 **Settings › AI helper › AI service**，选择服务，粘贴 key，点 **Save and test connection**，再选一个模型。
3. **测水平。** 打开 **Find my level**，答完 20 道题，点 **Use this level**。

之后添加材料时，会看到 **Pick with AI**（用 AI 挑词）开关，默认打开。关掉它，就改用内置词典挑词。
AI 服务按用量收费，由你直接付给服务商，和聊天会员是分开的。

### 3. 开始听

点 **Play now**，或者在某个列表里点 ▶。每个词会依次读：

1. 单词或表达
2. 拼写（只读生词，简单的表达不拼）
3. 中文意思
4. 例句，放慢速度，并在短语之间稍作停顿

下次会从上次停下的地方继续。锁屏界面和耳机上的按键也能控制播放。

### 4. 连上耳机就自动播放

耳边词打开着，或者刚用过时，会自己发现耳机已连接。但 iOS 不会唤醒已经关闭的应用，所以要设置一次自动化：

1. 打开 **快捷指令** › **自动化** › **新建自动化** › **蓝牙**。
2. 选你的耳机，勾选 **已连接**，并设为 **立即运行**。
3. 添加操作 **Start Earside Listening**。

它只在你设定的时段内播放。默认是工作日 07:30–09:00 和 18:00–21:00，可以在 **Settings › Active hours** 里改。

### 5. 重点学你在意的词

- **收藏：** 点 ☆ 就会加入 **My words**（我的单词），正在朗读时也可以点。
- **已经会了：** 点 **I know this one**，或在列表里向左滑，这个词就不再播放。
- **搜索：** 用英文或中文，搜索你添加的所有内容。
- **只听收藏：** 在 **Settings › Play from** 里选 **My words**。
- **只听单词或只听表达：** 在 **Settings › What to read** 里选。

### 6. 换更好听的声音

iOS 自带的声音比较机械，可以免费下载更好的：

1. 打开 iOS 的 **设置 › 辅助功能**，找到 **Read & Speak**（旧版系统叫“朗读内容”），进入“声音”。
2. 各下载一个英文和中文声音，选标有“高级”（Premium）或“增强”（Enhanced）的。
3. 回到耳边词，在 **Settings › Voices** 里选中它们。

如果例句读得太快，把 **Sentence speed** 调低。

## 隐私

- 单词、列表和设置都保存在你的 iPhone 上。耳边词没有服务器，没有广告，也不追踪你。
- API key 保存在 iPhone 的钥匙串里，只会发给你选的那家服务。
- 开启 AI 后，你添加的文字和测试答案会发给该服务。不用 AI 时，只有视频链接需要联网。

## 遇到问题

| 问题 | 试试这样做 |
| --- | --- |
| **连上耳机没有自动播放** | 看看是否在设定的时段内，今天是否点过 **Stop for today**。每次播放结束后，要等 5 分钟才会再次自动开始。如果应用已经关闭，需要先设置上面的快捷指令。 |
| **有线耳机不会触发** | 快捷指令检测不到有线耳机，只有打开耳边词时才有效。 |
| **AI 连接失败** | 检查 key 是否完整、账户里是否有余额。通义千问还要选对地区（China 或 International）。 |
| **YouTube 链接打不开** | 视频必须有英文字幕。YouTube 有时会改变字幕的提供方式，链接可能暂时失效，可以改为粘贴字幕文字。 |
| **应用突然打不开了** | 免费 Apple 账户安装的应用 7 天后过期，在 Xcode 里重新运行一次。 |
| **意思或例句有点奇怪** | 内置词典很大，但不完美。开启 AI 挑词，可以得到更贴合原文的意思。 |

## 开发者

使用 SwiftUI 和 SwiftData，没有第三方依赖。代码结构、测试和词典的生成方法见
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)（英文）。欢迎提交 issue 和 pull request。

## 致谢

- 单词、音标和中文释义：[ECDICT](https://github.com/skywind3000/ECDICT)（MIT）
- 例句和翻译：[Tatoeba](https://tatoeba.org) 的贡献者（CC BY 2.0 FR）

耳边词的代码采用 [MIT 许可证](LICENSE)。词典数据沿用各自的许可证，详见
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
