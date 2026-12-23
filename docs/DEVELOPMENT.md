# Developing Earside

SwiftUI and SwiftData, iOS 17+, no third-party packages. Built and tested with Xcode 27.3.

## Run the tests

The logic (word picking, spelling rules, schedule, subtitles, AI requests, the level quiz) lives in
the `EarsideCore` package and is tested on the Mac:

```bash
cd EarsideCore && swift test
```

`EARSIDE_LIVE=1 swift test` also fetches a real YouTube transcript.

## Where things are

| Piece | Where |
| --- | --- |
| Word and expression finder, level filter | `EarsideCore/Sources/EarsideCore/Extractor.swift`, `Level.swift` |
| Matching example sentences to the meaning shown | `SenseMatch.swift` |
| What gets read, in what order | `SpeechScript.swift`, `SentencePhrasing.swift` |
| Active hours, auto-play rules, queue order | `Schedule.swift` |
| YouTube, `.srt` and `.vtt` subtitles | `Subtitles.swift` |
| AI services, AI word picking, level test | `AIClient.swift`, `AIPicker.swift`, `LevelTest.swift` |
| PDF text, and OCR for scans | `Earside/Services/SourceImporter.swift` |
| Speech player, session timer, lock-screen controls | `Earside/Services/ListeningPlayer.swift` |
| API keys in the Keychain | `Earside/Services/AIService.swift` |
| Shortcuts action for the headphone trigger | `Earside/Intents/ListeningIntents.swift` |
| Screens | `Earside/UI/` |

## Signing

`Config/Signing.xcconfig` makes the bundle id from your team id, so it is unique without editing
anything. To keep your team out of the project file, create `Config/Local.xcconfig` (ignored by git)
instead of choosing a team in Xcode:

```
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

## How words are picked without AI

1. Expressions first: each sentence is matched against 41,600 dictionary phrases, including
   separated ones ("rule it out"). Expressions made only of easy words are skipped when they are
   very common or their meaning is just the words' meanings.
2. Then single words: names, contractions and words at or below the chosen level are skipped, using
   frequency rank and exam word lists.
3. A source gives at most 120 words and 30 expressions.

## How example sentences are chosen

- The dictionary build leaves out sentences where the word is a name ("Harry had to…" for "harry") and
  prefers ones whose translation shows the listed meaning.
- An -ed or -ing form used as an adjective is listed as it is ("harried", not "harry").
- When the AI gives a meaning from the text, only dictionary sentences that fit it are used. If there
  are none, the app reads the sentence from the text.

## AI requests

- Claude uses the Messages API with structured outputs. ChatGPT, DeepSeek, Qwen and other services
  use the OpenAI-style Chat Completions API in JSON mode.
- Texts over 40,000 characters go in up to four parts; anything beyond that is not read by the AI.
- Requests have been tested against a local stand-in service and in unit tests, not yet against
  every real service. Reports are welcome.

## Rebuild the dictionary

You need `ecdict.csv` from [ECDICT](https://github.com/skywind3000/ECDICT) and three files from
[Tatoeba's exports](https://downloads.tatoeba.org/exports/per_language/), unpacked into one folder:
`eng_sentences.tsv`, `cmn_sentences.tsv` and `eng-cmn_links.tsv`.

```bash
python3 -I tools/build_dictionary.py path/to/ecdict.csv path/to/tatoeba Earside/Resources/dictionary.sqlite
```
