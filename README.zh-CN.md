<p align="center">
  <img src="docs/images/icon.png" width="112" alt="耳边词图标">
</p>

<h1 align="center">耳边词 · Earside</h1>

<p align="center">
  <b>AI 帮你找出该学的词，戴上耳机就能听。</b><br>
  给想学好英语、却很难每天坐下来背单词的人做的 iPhone 应用。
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

很多人想学好英语，难就难在每天专门抽时间背单词。你可以把正在读的文章、PDF 或视频字幕交给耳边词，让它从里面找词。戴上耳机，它就把单词、拼写、中文意思和例句读给你听。

比如：

> **lethargic** → *L, E, T, H, A, R, G, I, C* → 昏睡的，无生气的 → *"I felt sleepy in the lethargic air of Sunday afternoon."*

这是一个人用 AI 辅助编程做的小工具，免费、开源，放在 GitHub 上。

## ✨ 让 AI 帮你找出该学的词

<p align="center">
  <img src="docs/images/ai-service.png" width="30%" alt="选择 AI 服务：Claude、ChatGPT、DeepSeek、通义千问等">
  <img src="docs/images/ai-quiz.png" width="30%" alt="水平测试：rugged 在句子里是什么意思">
  <img src="docs/images/ai-result.png" width="30%" alt="测试结果：CET-6+，约 6400 词">
</p>

你把材料交给耳边词后，AI 会按你的英语水平挑出值得花时间的词和表达，再告诉你它们在原句里是什么意思。同一个词换个句子，意思可能完全不同，比如 **bank** 可以是“银行”，也可以是“河岸”。

它能帮上两个忙：

- **测水平（Find my level）。** 应用会从六个词频段里选词。每道题的例句和干扰选项由 AI 生成，共 20 题；答对后题目变难，答错后变简单。做完后，AI 会估算你的词汇量，给出大致水平和建议。
- **挑词（Pick with AI）。** AI 会读你的材料，按你的水平挑出单词和表达，并说明它们在原句里的中文意思。音标和拼读来自内置词典；例句优先用词典里意思对得上的，没有合适的，就读你材料里的原句。

支持 **Claude、ChatGPT、DeepSeek、通义千问**，也支持其他兼容 OpenAI 接口的服务。你需要使用自己的 API key，费用按用量直接支付给服务商；聊天会员不包含 API 用量。

[三步开启 AI](#2-开启-ai)。不使用 AI 也没关系，应用会根据词频和考试词表，在手机上用内置词典挑词。

<sub>截图中的内容是示例。AI 功能刚推出，目前只用模拟服务测试过，还没有用真实账户逐一验证。如果你使用的服务连接失败，欢迎[提交 issue](https://github.com/craifted/earside/issues)。</sub>

## 用起来是什么样

粘贴一篇文章，水平选六级（CET-6），点 **Find words**，词库里就会出现一批单词。每张卡片都有音标、中文意思、词典例句，以及这个词在你文章里的原句。早上出门戴上 AirPods，耳边词会依次读单词、拼读、中文意思和放慢的例句。听到想记住的，点 ☆ 收藏；已经会的就点 **I know this one**，以后不会再读它。到公司摘下耳机，播放会暂停；晚上重新戴上，可以从上次停下的地方接着听。

每次播放可以设为 10、20、30 分钟，或者一直播放到听完。

## 安装

耳边词没有上架 App Store，需要用 Mac 上的 Xcode 安装到 iPhone。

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

应用界面是英文的，下面保留按钮的英文名称，方便你在手机上找到它们。

### 1. 添加学习材料

在 **Library**（词库）点 **+**，选择一种来源：

| 来源 | 说明 |
| --- | --- |
| **PDF file** | 没有密码的 PDF。扫描件会在手机上识别文字。 |
| **Paste text** | 粘贴文字，最多 50,000 个字符。 |
| **Video link** | 有英文字幕的 YouTube 视频，或 `.srt`、`.vtt` 字幕文件的直接链接。 |

选好水平（四级、六级、雅思或 GRE），点 **Find words**（找单词）。

### 2. 开启 AI

1. **申请 API key。** 到你想用的服务网站创建：

   | 服务 | 申请地址 |
   | --- | --- |
   | Claude | [platform.claude.com](https://platform.claude.com) |
   | ChatGPT | [platform.openai.com](https://platform.openai.com) |
   | DeepSeek | [platform.deepseek.com](https://platform.deepseek.com) |
   | 通义千问 | [阿里云百炼](https://bailian.console.aliyun.com) |

2. **连接服务。** 打开 **Settings › AI helper › AI service**，选择服务，粘贴 key，点 **Save and test connection**，再选一个模型。
3. **测水平。** 打开 **Find my level**，答完 20 道题，点 **Use this level**。

之后添加材料时会看到 **Pick with AI**（用 AI 挑词）开关，默认打开。关掉后，应用会改用内置词典挑词。

AI 服务按用量收费，由你直接支付给服务商，和聊天会员分开计算。

### 3. 开始听

点 **Play now**，或者在某个列表里点播放按钮。每个词会按这个顺序读：

1. 单词或表达
2. 拼写。如果是表达，只拼里面的生词；全是简单词就不拼
3. 中文意思
4. 例句，读得慢一些，短语之间会停一下

下次会从上次停下的地方继续。锁屏界面和耳机上的按键也能控制播放。

### 4. 连上耳机就自动播放

耳边词开着，或者刚刚用过时，连上耳机它就能自己发现。应用完全关闭后，iOS 不会主动把它打开，需要设置一次快捷指令：

1. 打开 **快捷指令** › **自动化** › **新建自动化** › **蓝牙**。
2. 选你的耳机，勾选 **已连接**，并设为 **立即运行**。
3. 添加操作 **Start Earside Listening**。

它只在你设定的时段里自动播放，默认是工作日 07:30–09:00 和 18:00–21:00，可以在 **Settings › Active hours** 里改。播放结束后的 5 分钟内，再连耳机也不会自动开始。想自己听，随时点 **Play now** 就行。

### 5. 重点学你在意的词

- 点 ☆ 收藏单词，它会进入 **My words**（我的单词）；朗读过程中也可以收藏。
- 点 **I know this one**，或在列表里向左滑。以后就不会再读这个词。
- 可以用英文或中文搜索所有已添加的材料。
- 在 **Settings › Play from** 里选 **My words**，只播放收藏的词。
- 在 **Settings › What to read** 里选择只读单词、只读表达，或两者都读。

### 6. 换更自然的声音

iOS 自带的声音比较机械，可以免费下载更自然的声音：

1. 打开 iOS 的 **设置 › 辅助功能 › Read & Speak › 声音**。旧版 iOS 里，这一项可能叫“朗读内容”。
2. 分别下载英文和中文声音，选择标有“高级”（Premium）或“增强”（Enhanced）的声音。
3. 回到耳边词，在 **Settings › Voices** 中选中它们。

如果例句读得太快，可以调低 **Sentence speed**。

## 隐私

- 单词、列表和设置都保存在你的 iPhone 上。耳边词没有服务器、广告，也不追踪你。
- API key 保存在 iPhone 的钥匙串里，只会发送给你选择的服务。
- 开启 AI 后，你添加的文字和测试答案会发给你选的那家服务。不使用 AI 时，只有视频链接需要联网。

## 遇到问题

| 问题 | 试试这样做 |
| --- | --- |
| **连上耳机没有自动播放** | 看看现在是不是在设定的时段里，今天有没有点过 **Stop for today**。播放结束后要等 5 分钟才会再次自动开始。如果应用已经关闭，要先设置好上面的快捷指令。 |
| **有线耳机不会触发** | 耳边词打开着时，插上有线耳机可以正常使用。应用关掉后，快捷指令检测不到有线耳机，所以没法靠它自动触发。 |
| **AI 连接失败** | 检查 key 是否完整、账户里是否有余额。通义千问还要确认选择了正确的地区（China 或 International）。 |
| **YouTube 链接打不开** | 视频必须有英文字幕。YouTube 有时会改变字幕的提供方式，链接可能暂时失效，可以改为粘贴字幕文字。 |
| **应用突然打不开了** | 免费 Apple 账户安装的应用 7 天后过期，在 Xcode 里重新运行一次。 |
| **意思或例句有点奇怪** | 内置词典给的是常见意思，不一定正好是你文章里的那个。开启 AI 挑词，会按原文给出意思。 |

## 开发者

耳边词使用 SwiftUI 和 SwiftData，没有第三方依赖。代码结构、测试和词典的生成方法见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)（英文）。欢迎提交 issue 和 pull request。

## 致谢

- 单词、音标和中文释义：[ECDICT](https://github.com/skywind3000/ECDICT)（MIT）
- 例句和翻译：[Tatoeba](https://tatoeba.org) 的贡献者（CC BY 2.0 FR）

耳边词的代码采用 [MIT 许可证](LICENSE)。词典数据沿用各自的许可证，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
