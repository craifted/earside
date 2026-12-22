<p align="center">
  <img src="docs/images/icon.png" width="112" alt="Earside app icon">
</p>

<h1 align="center">Earside · 耳边词</h1>

<p align="center">
  <b>Put your headphones on. Learn the words you actually ran into.</b><br>
  An iPhone app for Chinese speakers who want better English but never sit down to study it.
</p>

<p align="center">
  <img alt="iOS 17 or later" src="https://img.shields.io/badge/iOS-17%2B-2E5D4A">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-806332">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-2A3C5C"></a>
</p>

<p align="center">
  <img src="docs/images/library.png" width="24%" alt="Library: your sources, search and starred words">
  <img src="docs/images/words.png" width="24%" alt="A word list with Chinese meanings and example sentences">
  <img src="docs/images/listen.png" width="24%" alt="Listen: the word lethargic being spelled aloud">
  <img src="docs/images/settings.png" width="24%" alt="Settings: auto-play, what to read and session length">
</p>

Give Earside a PDF, some text or a YouTube link. It picks out the words and expressions you probably
don't know, then reads them to you when your headphones connect:

> **lethargic** → *L, E, T, H, A, R, G, I, C* → 昏睡的，无生气的 → *"I felt sleepy in the lethargic air of Sunday afternoon."*

**中文简介：** 把 PDF、文章或 YouTube 链接交给耳边词，它会挑出你可能不认识的单词和表达。戴上耳机，它就按“单词 → 拼写 → 中文意思 → 例句”读给你听，不用专门抽时间背单词。

## Why you might like it

- **Your own material.** The words come from what you read and watch, not from a preset list.
- **No study time needed.** It plays by itself on your commute, for 10, 20 or 30 minutes.
- **Matched to your level.** Choose CET-4, CET-6, IELTS or GRE, and easier words are left out.
- **Works without an account.** Word picking and 41,000 dictionary entries with examples are built in and run on your phone.
- **AI if you want it.** Connect Claude, ChatGPT, DeepSeek or Qwen with your own key.

## Install

Earside isn't on the App Store. You install it from a Mac with Xcode, which is free.

**You need:** a Mac, an iPhone with iOS 17 or later, a cable and an Apple ID.

1. **Get Xcode** from the Mac App Store and open it once, so it can install iOS support.
2. **Download Earside.** Click **Code › Download ZIP** at the top of this page and unzip it, or run:

   ```bash
   git clone https://github.com/craifted/earside.git
   ```

3. **Open** `Earside.xcodeproj`.
4. **Add your Apple ID** in **Xcode › Settings › Accounts**.
5. **Choose your team.** Click the blue **Earside** project in the left sidebar, then the **Earside** target › **Signing & Capabilities** › **Team**.
6. **Connect your iPhone,** unlock it and tap **Trust**. If iOS asks for Developer Mode, turn it on in **Settings › Privacy & Security › Developer Mode**. The phone restarts.
7. **Press ▶ Run** in Xcode, with your iPhone selected at the top of the window.
8. **First time only:** if the iPhone says "Untrusted Developer", go to **Settings › General › VPN & Device Management**, tap your Apple ID and tap **Trust**.

> [!NOTE]
> With a free Apple ID, the app stops opening after 7 days. Connect your iPhone and press Run again to renew it; your words stay. A paid Apple Developer account extends this to a year.

Just want a look? Choose any iPhone simulator in step 7. You don't need a phone or a team for that.

## User guide

### 1. Add something to learn from

Tap **+** in the Library and choose one:

| Source | What works |
| --- | --- |
| **PDF file** | PDFs without a password. Scanned pages are read with on-device text recognition. |
| **Paste text** | Up to 50,000 characters. |
| **Video link** | YouTube videos with English subtitles, or a direct link to an `.srt` or `.vtt` file. |

Pick your level, then tap **Find words**.

### 2. Listen

Tap **Play now**, or play a single list with the ▶ button. For each word you hear:

1. the word or expression
2. its spelling, for new words (easy expressions aren't spelled)
3. the Chinese meaning
4. an example sentence, read slowly with short pauses

Next time, Earside carries on from where you stopped. Lock-screen and headphone buttons work too.

### 3. Make it start with your headphones

Earside notices your headphones by itself while it's open or was just used. iOS won't wake a closed
app, so for every other time, set this up once:

1. Open the **Shortcuts** app › **Automation** › **New Automation** › **Bluetooth**.
2. Pick your headphones, choose **Is Connected** and **Run Immediately**.
3. Add the action **Start Earside Listening**.

It only starts during your **active hours**. At first these are weekdays, 07:30–09:00 and 18:00–21:00.
Change them in **Settings › Active hours**.

### 4. Focus on the words that matter

- **Star** a word with ☆, even while it's being read, to collect it in **My words**.
- **I know this one** takes a word out of the rotation. You can also swipe left on it in a list.
- **Search** in English or Chinese, across everything you've added.
- **Settings › Play from** makes auto-play read only My words.
- **Settings › What to read** switches between words, expressions or both.

### 5. Get a better voice

The voices that come with iOS sound robotic. Better ones are free:

1. In iOS, open **Settings › Accessibility › Read & Speak › Voices** (called **Spoken Content** on older versions).
2. Download an English and a Chinese voice marked **Premium** or **Enhanced**.
3. Choose them in Earside under **Settings › Voices**.

If sentences are too fast, lower **Sentence speed**.

### 6. Use AI (optional)

In **Settings › AI helper › AI service**, choose Claude, ChatGPT, DeepSeek, Qwen or another
OpenAI-compatible service, and paste your API key.

- **Find my level** is a 20-question quiz that adapts to your answers and estimates how many words you know.
- **Pick with AI** chooses words for your level and gives the meaning used in your text.

You pay the AI service for what you use.

## Privacy

- Your words, lists and settings stay on your iPhone. Earside has no server, ads or tracking.
- API keys are kept in the iPhone Keychain and sent only to the service you chose.
- With AI on, the text you add and your quiz answers go to that service. Without AI, only video links use the internet.

## Something not working?

| Problem | Try this |
| --- | --- |
| **It doesn't start with my headphones** | Check your active hours, and whether you tapped **Stop for today**. Earside also waits 5 minutes after a session ends. If the app was closed, you need the Shortcuts automation above. |
| **Wired headphones don't start it** | Shortcuts can't detect them, so they only work while Earside is open. |
| **A YouTube link fails** | The video needs English subtitles. YouTube sometimes changes how they're delivered, which can break links for a while. Paste the transcript instead. |
| **The app won't open any more** | With a free Apple ID it expires after 7 days. Press Run in Xcode again. |
| **A meaning or example looks odd** | The built-in dictionary is large but not perfect. AI picking gives meanings that fit your text. |

## For developers

SwiftUI and SwiftData, with no third-party packages. See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)
for the code layout, the tests and how to rebuild the dictionary. Issues and pull requests are welcome.

## Credits

- Words, phonetics and Chinese meanings: [ECDICT](https://github.com/skywind3000/ECDICT) (MIT)
- Example sentences and translations: [Tatoeba](https://tatoeba.org) contributors (CC BY 2.0 FR)

Earside's code is under the [MIT license](LICENSE). The dictionary data keeps its own licenses, listed
in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
