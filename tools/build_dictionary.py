#!/usr/bin/env python3
"""Build the SQLite dictionary the app bundles, from two free sources:

  ECDICT  https://github.com/skywind3000/ECDICT  (MIT)          words, phonetics, Chinese meanings, phrases
  Tatoeba https://tatoeba.org                    (CC BY 2.0 FR) example sentences with Chinese translations

Usage:
  python3 -I tools/build_dictionary.py ecdict.csv TATOEBA_DIR Earside/Resources/dictionary.sqlite

TATOEBA_DIR holds eng_sentences.tsv, cmn_sentences.tsv and eng-cmn_links.tsv from
https://downloads.tatoeba.org/exports/per_language/ (unpacked).

Tables:
  words(word, phonetic, zh, rank, tags)  single words worth learning
  forms(form, lemma)                     inflections -> base form (went -> go)
  phrases(phrase, first, zh, ntok, freq, literal)
                                         multi-word expressions; freq = Tatoeba sentences using it,
                                         literal = 1 when its meaning is just its words' meanings
  examples(term, n, en, zh)              up to 3 dictionary example sentences per word or phrase
  adjectives(form, phonetic, zh)         -ed/-ing forms that are adjectives of their own (harried, compelling)
  names(form)                            words that, with a capital, are usually a name (Harry, Mark)
"""
import csv
import heapq
import multiprocessing as mp
import os
import re
import sqlite3
import sys
from collections import Counter, defaultdict

PLACEHOLDERS = {"sb", "sth", "somebody", "something", "someone", "one's", "oneself", "sb's", "sth's"}
OBJECT_SLOTS = {"sb", "sth", "somebody", "something", "someone"}
POSSESSIVE_SLOTS = {"one's", "sb's", "sth's"}
POSSESSIVES = {"my", "your", "his", "her", "its", "our", "their", "one's"}
REFLEXIVES = {"myself", "yourself", "himself", "herself", "itself", "ourselves", "yourselves", "themselves", "oneself"}
FUNC = {
    "a", "an", "the", "to", "of", "in", "on", "at", "for", "with", "by", "up", "down", "out", "off",
    "over", "into", "onto", "from", "about", "away", "back", "through", "around", "round", "as",
    "under", "after", "upon", "against", "along", "across", "it", "no", "not", "all", "aside", "apart",
    "together", "forward", "behind", "beyond", "within", "without", "before", "between",
} | PLACEHOLDERS
PARTICLES = {"up", "down", "out", "off", "over", "away", "back", "in", "on", "around", "through", "about",
             "for", "to", "of", "with", "from", "by", "at", "into"}
# Particles that can sit after an object: "figure it out", "turn the lights off".
SEPARABLE = {"up", "down", "out", "off", "over", "away", "back", "around", "through", "along", "aside",
             "apart", "together", "forward"}
ARTICLES = {"a", "an", "the"}
CONJ_START = {"and", "or", "but", "so", "if", "than", "such", "it", "that", "this", "there", "then"}
# Verb + noun pairs with these verbs are collocations worth keeping ("make sense", "take place").
LIGHT_VERBS = {"make", "take", "have", "do", "get", "give", "pay", "keep", "catch", "hold", "lose", "play",
               "run", "set", "draw", "break", "bear", "come", "go", "put", "raise", "throw", "lay", "strike"}
# Taught in the first years of school: never worth an audio slot.
BASIC = set("""
go to|go out|go back|go home|go in|go up|go down|go away|go for|go with|come in|come back|come here|come to|
come from|come with|come home|get up|get in|get out|get on|get off|get back|get home|get to|sit down|
stand up|wake up|look at|look for|listen to|talk to|talk about|talk with|think about|think of|wait for|
ask for|pay for|look like|belong to|write to|speak to|speak with|agree with|play with|live in|live with|
work in|work for|work with|run away|turn on|turn off|put on|take off|clean up|hurry up|grow up|
give back|arrive at|arrive in|at home|at school|at night|at work|in the morning|in the afternoon|
in the evening|by bus|by car|by train|by plane|by bike|on foot|a lot|a few|a little|lots of|a lot of|
thank you|a bit|at first|at last|on time|in time|all day|every day|each other|next to|in front of|
far from|close to|because of|such as|more than|less than|as well|too much|so much|very much|how much|
how many|at all|not at all|after school|right now|this morning|last night|of course|at once|go shopping|
go swimming|have fun|have a good time|have breakfast|have lunch|have dinner|do homework|take a walk|
take a photo|take a picture|watch tv|play football|play basketball|get to know|be good at|be afraid of|
be interested in|be able to|be from|be in|be at|be on|be with|be for|be like|in the end|at the end|
at the same time|for example|all right|in the world|on the phone|in english|in chinese|at the moment|
one day|some day|the next day|a long time|for a long time|in a hurry|on the way|by the way|make it|
in this way|in one|in some way|in that way|of value|as to
""".replace("\n", "").split("|"))
LITERAL_PREPS = {"at", "to", "in", "for", "with", "of", "on", "from", "by", "about", "into"}
# A very common verb or adjective plus a preposition is usually just the two words ("give to",
# "work at", "full of"). These are the ones whose meaning you can't guess from the parts.
IDIOMATIC_PAIRS = set('''
deal with|look after|take after|look into|run into|come by|make for|get at|go about|take on|take to|
stand for|call for|account for|result in|result from|stick to|object to|lie in|act on|count on|live on|
go without|do without|run for|see to|fall for|pass for|answer for|settle for|pick on|hit on|turn to|
come into|come upon|look upon|look on|go into|get into|break into|fall into|enter into|turn into|
burst into|bump into|talk into|carry on|hold on|go on|keep on|move on|catch on|hang on|pass on|
work on|try on|draw on|build on|touch on|frown on|bank on|call on|give in|take in|set in|fill in|
check in|drop in|break in|fit in|join in|sink in|turn in|hand in|kick in|pitch in|cave in|chip in|
bring in|let in|put in|settle in|bring about|come about|set about|see about|aim at|hint at|jump at|
marvel at|stare at|point at|laugh at|glance at|care for|apply for|vote for|long for|opt for|allow for|
provide for|head for|send for|speak for|do for|do with|part with|side with|meet with|live with|
comply with|interfere with|reason with|bear with|toy with|tamper with|attend to|refer to|lead to|
look to|add to|amount to|contribute to|adapt to|adjust to|respond to|react to|relate to|resort to|
owe to|point to|subscribe to|succumb to|approve of|dream of|dispose of|make of|die of|die from|
smell of|speak of|know of|suffer from|differ from|derive from|stem from|recover from|benefit from|
refrain from|keep from|date from|emerge from|stand by|go by|abide by|swear by|drop by|get by|
stop by|depend on|focus on|concentrate on|comment on|dwell on|base on|decide on|agree on|reflect on|
impose on|operate on|spend on|succeed in|consist in|engage in|participate in|invest in|
specialize in|persist in|indulge in|aware of|proud of|capable of|responsible for|familiar with|
similar to|short of|sure of|used to|free from|free of|typical of|true of|involved in|related to|
known for|famous for|known as|regard as|serve as|act as|come across|run across|get across|
think twice|feel like|break with|keep to|keep at|stand up for
'''.replace("\n", "").split("|"))
SKIP_FIRST = {"to", "not"}
LITERAL_ZH = re.compile(r"^(\[[^\]]*\]\s*)?(在|乘|坐|用|从|到|于|对|向|以|按|由|骑|开)")
POS_MAP = {"a.": "adj.", "ad.": "adv.", "art.": "art.", "aux.": "aux."}
DOMAIN = re.compile(r"^\[[^\]]{1,6}\]\s*")
WORD_RE = re.compile(r"^[a-z]+(?:[-'][a-z]+)*$")
PHRASE_RE = re.compile(r"^[a-z' -]+$")
TOKEN_RE = re.compile(r"[A-Za-z]+(?:['-][A-Za-z]+)*")
BREAK_RE = re.compile(r"[,;:()\[\]\"—–-]")
EXTRA_FORMS = {"am": "be", "are": "be", "is": "be", "was": "be", "were": "be", "been": "be", "being": "be",
               "has": "have", "had": "have", "having": "have", "does": "do", "did": "do", "done": "do"}
NAMES = {"tom", "mary", "john", "alice", "bob", "ken", "jack", "sami", "layla", "yanni", "ziri", "skura",
         "mennad", "baya", "rima", "fadil", "dan", "linda", "mike", "jim"}

# Common traditional characters, used to prefer a simplified translation when Tatoeba has both.
# The chosen translations are then converted with the system's Hant-Hans transform (tools/t2s.swift).
TRAD = set("們這個說説會為爲麼時嗎來對過還問開關東車長門間見覺學認識讓給從點現發後裡裏經頭動機電話語讀寫聽買賣錢貴飯館"
           "號兒媽爺爾歡愛氣誰幾兩樣種歲萬與無爭戰國華漢雙難題業書筆紙畫場園區縣鄉鎮廣樓燈熱涼風雲陽魚鳥馬貓雞豬蟲樹葉"
           "藥醫體腦臉腳髮聲響戲視網線紅綠藍黃顏運進遠邊達選適連遲週錯鐘錶針鏡銀鐵鋼隊際陸險隨雖離靜須順領頁願類顯飛飲"
           "參劃優臨倫譽脅著麵")


def to_simplified(texts):
    """Converts many strings at once through tools/t2s.swift."""
    import subprocess
    script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "t2s.swift")
    joined = "\n".join(t.replace("\n", " ") for t in texts) + "\n"
    out = subprocess.run(["swift", script], input=joined, capture_output=True, text=True, check=True).stdout
    lines = out.split("\n")[:len(texts)]
    assert len(lines) == len(texts), (len(lines), len(texts))
    return lines


def clean_zh(raw: str, limit: int = 14, total: int = 22) -> str:
    lines = [l.strip() for l in raw.replace("\\n", "\n").split("\n") if l.strip()]
    plain = [l for l in lines if not DOMAIN.match(l)]
    tagged = [DOMAIN.sub("", l) for l in lines if DOMAIN.match(l) and not l.startswith("[网络]")]
    web = [DOMAIN.sub("", l) for l in lines if l.startswith("[网络]")]
    chosen = (plain or tagged or web)[:2]
    out, used = [], 0
    for line in chosen:
        if out and used >= total - 4:
            break
        m = re.match(r"^([a-z]+\.)\s*(.*)$", line)
        pos, body = (m.group(1), m.group(2)) if m else ("", line)
        pos = POS_MAP.get(pos, pos)
        senses = [balance(s.strip()) for s in re.split(r"[,，;；]", body)]
        senses = [s for s in senses if s]
        if out:
            senses = senses[:2]
        keep, length = [], 0
        for s in senses:
            if keep and (length + len(s) > limit or len(keep) >= 4):
                break
            keep.append(s)
            length += len(s)
        if keep:
            out.append((pos + " " if pos else "") + "，".join(keep))
            used += length
    return "；".join(out)


def balance(s: str) -> str:
    """Drops brackets left unpaired when a long gloss is cut into senses."""
    s = s.lstrip("[").rstrip("]")
    for o, c in (("(", ")"), ("（", "）"), ("[", "]")):
        if s.count(o) != s.count(c):
            s = s.replace(o, "").replace(c, "")
    return s.strip()


SENSE_SPLIT = re.compile(r"[，,；;、\s/]+")


def senses(raw: str) -> set:
    """Every Chinese sense in an ECDICT translation: "vt. 画，拉；n. 抽签" -> {"画", "拉", "抽签"}."""
    out = set()
    for line in raw.replace("\\n", "\n").split("\n"):
        line = DOMAIN.sub("", line.strip())
        line = re.sub(r"^[a-z]+\.\s*", "", line)
        line = re.sub(r"[（(\[<].*?[)）\]>]", "", line)
        for s in SENSE_SPLIT.split(line):
            s = s.strip("的地得了…. ")
            if s and not s.isascii():
                out.add(s)
    return out


def is_literal(phrase_toks, phrase_zh: str, word_zh: dict) -> bool:
    """True when every content word's own meaning shows up in the expression's meaning:
    "make a choice" 选择 (choice 选择), "draw a line" 画一条线 (draw 画, line 线). Idioms like
    "might as well" 不妨 or "side by side" 并排 don't reuse their words' meanings."""
    content = [t for t in phrase_toks if t not in FUNC and t not in LIGHT_VERBS and t != "be"]
    if not content:
        return False
    zh = DOMAIN.sub("", phrase_zh)
    return all(any(s in zh for s in senses(word_zh.get(t, ""))) for t in content)


def rank_of(row) -> int:
    ranks = [int(x) for x in (row["frq"], row["bnc"]) if x and x.isdigit() and int(x) > 0]
    return min(ranks) if ranks else 0


# Characters too common to show that a translation uses a word's meaning.
COMMON_ZH = set("的地得了着过是在有不使人们这那他她它我你一个上下中大小与和或及其被把对于为以之等某物事者性化可能会到出来去用作成")


def zh_key(zh: str) -> set:
    """The telling characters of a Chinese meaning: "n. 边缘，刀刃" -> {边 缘 刀 刃}."""
    zh = re.sub(r"[（(].*?[)）]", "", zh)
    return {c for c in zh if "\u4e00" <= c <= "\u9fff"} - COMMON_ZH


# ---------------------------------------------------------------- Tatoeba scan (worker side)

# Filled before the pool forks: forms, phrases_by_first, zh_of, keys (zh_key per term), adjectives
G = {}
BEFORE_ADJ = {"a", "an", "the", "very", "so", "too", "quite", "rather", "more", "most", "really", "extremely",
              "my", "your", "his", "her", "its", "our", "their", "some", "this", "that", "these", "those"}


def lemma(w: str) -> str:
    return EXTRA_FORMS.get(w) or G["forms"].get(w, w)


def tokenize(sentence: str):
    toks, prev = [], 0
    for m in TOKEN_RE.finditer(sentence):
        raw = m.group(0)
        low = raw.lower()
        if low.endswith("'s") and len(low) > 3:
            low = low[:-2]
        brk = bool(BREAK_RE.search(sentence[prev:m.start()]))
        prev = m.end()
        toks.append((raw, low, lemma(low), brk))
    return toks


def can_fill(t) -> bool:
    return not t[3] and t[1] not in PARTICLES and t[1] not in CONJ_START and t[2] not in ("be", "have", "do")


def match(pattern, k, toks, j, gap_used):
    if k == len(pattern):
        return j
    if j >= len(toks):
        return None
    p = pattern[k]
    if p in OBJECT_SLOTS:
        for n in (1, 2, 3):
            if j + n <= len(toks) and all(can_fill(t) for t in toks[j:j + n]):
                end = match(pattern, k + 1, toks, j + n, gap_used)
                if end is not None:
                    return end
        return None
    t = toks[j]
    if t[3]:
        return None
    if p in POSSESSIVE_SLOTS:
        ok = t[1] in POSSESSIVES or t[0].lower().endswith("'s")
    elif p == "oneself":
        ok = t[1] in REFLEXIVES
    else:
        ok = t[1] == p or t[2] == p
    if ok:
        end = match(pattern, k + 1, toks, j + 1, gap_used)
        if end is not None:
            return end
    verb_led = pattern[0] not in FUNC and (len(pattern) >= 3 or (len(pattern) == 2 and pattern[1] in SEPARABLE))
    if k == 1 and not gap_used and verb_led:
        for n in (1, 2, 3):
            if j + n < len(toks) and all(can_fill(t) for t in toks[j:j + n]):
                end = match(pattern, k, toks, j + n, True)
                if end is not None:
                    return end
    return None


def score(toks, has_zh: bool) -> int:
    n = len(toks)
    s = 100 if has_zh else 0
    s += 30 if 6 <= n <= 14 else 15 if 15 <= n <= 20 else 5
    s -= 6 * sum(1 for t in toks if t[1] in NAMES)
    return s


def fit(term, zh) -> int:
    """Raises sentences whose translation shows the term's listed meaning, lowers the others."""
    key = G["keys"].get(term)
    if not zh or not key:
        return 0
    return 20 if not key.isdisjoint(zh) else -40


def is_adjective_use(toks, i) -> bool:
    """"a harried mom", "she looked very harried" — not "harried by mosquitoes"."""
    after = toks[i + 1][1] if i + 1 < len(toks) and not toks[i + 1][3] else ""
    return i > 0 and not toks[i][3] and toks[i - 1][1] in BEFORE_ADJ and after not in ("by", "of", "to", "the", "a")


def push(best, term, sc, sid):
    heap = best[term]
    item = (sc, sid)
    if len(heap) < 3:
        heapq.heappush(heap, item)
    elif item > heap[0]:
        heapq.heapreplace(heap, item)


def scan(chunk):
    """Per term: best (score, id) sentences. Sentences where the word only appears with a capital
    at the start are kept apart, per form ("Harry"), until it's known whether that form is a name.
    Also counts word use, phrase use, and each form's use with and without a capital mid-sentence."""
    best, starts = defaultdict(list), defaultdict(list)
    word_use, phrase_use, low_use, cap_use = Counter(), Counter(), Counter(), Counter()
    zh_of, adjectives = G["zh_of"], G["adjectives"]
    for sid, text in chunk:
        toks = tokenize(text)
        if not 4 <= len(toks) <= 20 or "Tatoeba" in text:
            continue
        zh = zh_of.get(sid, "")
        sc = score(toks, bool(zh))
        seen = set()
        for i, t in enumerate(toks):
            lower = t[0][0].islower()
            if i > 0:
                if lower:
                    word_use[t[2]] += 1
                    low_use[t[1]] += 1
                else:
                    cap_use[t[1]] += 1  # "the Bran Castle"
            # "a harrowing experience" is an example of "harrowing", not of "harrow".
            term = t[1] if lower and t[1] in adjectives and is_adjective_use(toks, i) else t[2]
            if lower and term not in seen:
                seen.add(term)
                push(best, term, sc + fit(term, zh), sid)
        if toks[0][0][0].isupper() and toks[0][2] not in seen:
            seen.add(toks[0][2])
            push(starts, (toks[0][2], toks[0][1]), sc + fit(toks[0][2], zh), sid)
        present = {t[1] for t in toks} | {t[2] for t in toks}
        for i, t in enumerate(toks):
            if i > 0 and not t[0][0].islower():
                continue
            for first in {t[1], t[2]}:
                for phrase, pat, literals in G["phrases_by_first"].get(first, ()):
                    if phrase in seen or not literals <= present:
                        continue
                    if match(pat, 1, toks, i + 1, False) is not None:
                        seen.add(phrase)
                        phrase_use[phrase] += 1
                        push(best, phrase, sc + fit(phrase, zh), sid)
    return dict(best), dict(starts), word_use, phrase_use, low_use, cap_use


# ---------------------------------------------------------------- build

def main(src: str, tatoeba: str, dst: str) -> None:
    rows = list(csv.DictReader(open(src, encoding="utf-8")))
    ranks = {r["word"]: rank_of(r) for r in rows if WORD_RE.match(r["word"])}

    # Every inflection ECDICT knows, so Tatoeba sentences can be matched by base form.
    all_forms, lemma_rows, extra_rows = {}, {}, {}
    for r in rows:
        w = r["word"]
        if not WORD_RE.match(w):
            continue
        exchange = dict(p.split(":", 1) for p in r["exchange"].split("/") if ":" in p)
        base = exchange.get("0")
        if base and base != w and WORD_RE.match(base):
            all_forms.setdefault(w, base)
            continue
        for key in ("p", "d", "i", "3", "s", "r", "t"):
            f = exchange.get(key, "")
            if f and f != w and WORD_RE.match(f):
                all_forms.setdefault(f, w)
        if not r["translation"]:
            continue
        if rank_of(r) or r["tag"].strip() or r["collins"] or r["oxford"]:
            lemma_rows[w] = r
        else:
            extra_rows[w] = r  # admitted later if Tatoeba shows the word in real use

    # "-ed"/"-ing" forms that are adjectives with a meaning of their own.
    adjectives = {}
    for r in rows:
        w = r["word"]
        if w not in all_forms or not w.endswith(("ed", "ing", "en")):
            continue
        lines = [l.strip() for l in r["translation"].replace("\\n", "\n").split("\n") if l.strip()]
        if not lines or not lines[0].startswith("a. "):
            continue
        if not (r["collins"] or r["tag"].strip() or 0 < rank_of(r) <= 25000):
            continue
        zh = clean_zh("\n".join(l for l in lines if l.startswith("a. ")))
        if zh:
            adjectives[w] = (w, r["phonetic"].strip(), zh)

    # Phrase candidates (base filters only; usage-based ones come after the scan).
    candidates, literal_of = {}, {}
    word_zh = {r["word"]: r["translation"] for r in rows if WORD_RE.match(r["word"]) and r["translation"]}
    for r in rows:
        w = r["word"]
        if " " not in w or not PHRASE_RE.match(w) or not r["translation"]:
            continue
        toks = w.split()
        while toks and toks[-1] in PLACEHOLDERS:
            toks.pop()  # "lead to sth" -> "lead to"; a trailing slot matches anything
        w = " ".join(toks)
        if not 2 <= len(toks) <= 5 or toks[0] in PLACEHOLDERS or toks[0] in CONJ_START or w in candidates:
            continue
        if w in BASIC or toks[0] in SKIP_FIRST:
            continue
        if toks[0] in all_forms and w != "used to":
            continue  # "looking for": phrases are listed in base form ("look for")
        if not any(t in FUNC for t in toks) and not (toks[0] in LIGHT_VERBS and len(toks) <= 3):
            continue  # noun compounds and technical terms
        content = [t for t in toks if t not in FUNC and t != "be"]
        if any(t not in ranks for t in content):
            continue  # built on words that aren't real everyday words
        if len(toks) == 2:
            first, second = toks
            if first in ARTICLES and 0 < ranks.get(second, 0) <= 3000:
                continue  # "a few", "the same"
            if first in FUNC and LITERAL_ZH.match(r["translation"].strip()):
                continue  # "at home" 在家, "by plane" 乘飞机 — but "at stake", "on purpose" stay
            if second in {"a", "an", "the"} or EXTRA_FORMS.get(second, second) in {"be", "have", "do"}:
                continue  # "have been", "make do"
            if (first not in FUNC and second in LITERAL_PREPS and 0 < ranks.get(first, 0) <= 1000
                    and w not in IDIOMATIC_PAIRS):
                continue  # "try to", "give to", "full of" — but "deal with", "look after" stay
        if (toks[0] in FUNC and LITERAL_ZH.match(r["translation"].strip())
                and all(0 < ranks.get(t, 0) <= 2000 for t in content)):
            continue  # "in the country" 在乡下
        if (len(toks) == 3 and toks[1] in OBJECT_SLOTS and toks[2] in LITERAL_PREPS
                and 0 < ranks.get(toks[0], 0) <= 1000 and f"{toks[0]} {toks[2]}" not in IDIOMATIC_PAIRS):
            continue  # "hold sb to" would match "holds the key to"
        if (len(toks) == 3 and toks[0] == "be" and toks[2] in LITERAL_PREPS
                and 0 < ranks.get(toks[1], 0) <= 2000 and f"{toks[1]} {toks[2]}" not in IDIOMATIC_PAIRS):
            continue  # "be different from" — but "be akin to", "be aware of" stay
        zh = clean_zh(r["translation"])
        if zh:
            candidates[w] = (w, toks[0], zh, len(toks))
            literal_of[w] = is_literal(toks, r["translation"], word_zh)

    # "figure it out" is "figure out" with an object; the matcher handles the object itself.
    for w in list(candidates):
        toks = w.split()
        if len(toks) == 3 and toks[1] in {"it", "sth", "sb", "them", "one"} and f"{toks[0]} {toks[2]}" in candidates:
            del candidates[w]

    # Tatoeba
    eng = []
    with open(os.path.join(tatoeba, "eng_sentences.tsv"), encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) == 3:
                text = parts[2].strip()
                if text[:1].isupper() and text[-1:] in ".!?" and len(text) <= 160 and text.isascii():
                    eng.append((int(parts[0]), text))
    cmn = {}
    with open(os.path.join(tatoeba, "cmn_sentences.tsv"), encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) == 3:
                cmn[int(parts[0])] = parts[2].strip()
    zh_of = {}
    with open(os.path.join(tatoeba, "eng-cmn_links.tsv"), encoding="utf-8") as f:
        for line in f:
            a, b = (int(x) for x in line.split())
            if b in cmn:
                zh = cmn[b]
                old = zh_of.get(a)
                trad = sum(c in TRAD for c in zh)
                if old is None or trad < old[0] or (trad == old[0] and len(zh) < len(old[1])):
                    zh_of[a] = (trad, zh)
    zh_of = dict(zip(zh_of, to_simplified([v[1] for v in zh_of.values()])))
    print(f"tatoeba: {len(eng)} english sentences, {len(zh_of)} with chinese", flush=True)

    by_first = defaultdict(list)
    for w, (_, first, _, _) in candidates.items():
        pat = w.split()
        literals = {t for t in pat if t not in OBJECT_SLOTS and t not in POSSESSIVE_SLOTS and t != "oneself"}
        by_first[first].append((w, pat, literals))
    for lst in by_first.values():
        lst.sort(key=lambda x: -len(x[1]))
    keys = {w: zh_key(clean_zh(r["translation"])) for w, r in list(lemma_rows.items()) + list(extra_rows.items())}
    keys.update((w, zh_key(e[2])) for w, e in candidates.items())
    keys.update((w, zh_key(e[2])) for w, e in adjectives.items())
    G.update(forms=all_forms, phrases_by_first=dict(by_first), zh_of=zh_of, keys=keys, adjectives=adjectives)

    chunks = [eng[i:i + 20000] for i in range(0, len(eng), 20000)]
    best, starts, word_use, phrase_use = defaultdict(list), defaultdict(list), Counter(), Counter()
    low_use, cap_use = Counter(), Counter()
    with mp.get_context("fork").Pool() as pool:
        for b, st, wu, pu, lu, cu in pool.imap_unordered(scan, chunks):
            word_use.update(wu)
            phrase_use.update(pu)
            low_use.update(lu)
            cap_use.update(cu)
            for into, part in ((best, b), (starts, st)):
                for term, heap in part.items():
                    for sc, sid in heap:
                        push(into, term, sc, sid)

    # "Harry had to back out" is no example of "harry". A sentence that only has the word with a
    # capital at the start counts when that form is normally written without one.
    names = {f for f, n in cap_use.items() if n >= 2 and n * 4 > low_use[f]}
    unsure = Counter()
    for (term, form), heap in starts.items():
        if form in names or (cap_use[form] and not low_use[form]):
            unsure["name"] += 1
            continue
        if not low_use[form] and not word_use[term] and not any(
                zh_of.get(sid) and not keys.get(term, set()).isdisjoint(zh_of[sid]) for _, sid in heap):
            unsure["never seen in lower case"] += 1
            continue
        for sc, sid in heap:
            push(best, term, sc, sid)
    print("sentence starts left out:", dict(unsure), flush=True)
    text_of = dict(eng)

    # Words: ECDICT's ranked/tagged words, plus unranked ones Tatoeba uses (lower-case) 3+ times.
    words = {}
    for w, r in list(lemma_rows.items()) + [(w, r) for w, r in extra_rows.items() if word_use[w] >= 3]:
        lines = [l.strip() for l in r["translation"].replace("\\n", "\n").split("\n") if l.strip()]
        if all(DOMAIN.match(l) for l in lines) and not (r["tag"].strip() or r["collins"] or r["oxford"]):
            continue  # only a technical-field meaning ("donut" [医] 电子回旋加速器…)
        zh = clean_zh(r["translation"])
        if zh:
            words[w] = (w, r["phonetic"].strip(), zh, rank_of(r) or None, r["tag"].strip())
    # A form keeps pointing at its base word even when it has an entry of its own
    # ("ailing" -> "ail", "was" -> "be"), so the list shows one item per word.
    forms = {f: l for f, l in all_forms.items() if l in words}

    # Phrases: two very common words together must also show up in Tatoeba at least twice.
    phrases = {}
    for w, entry in candidates.items():
        toks = w.split()
        if len(toks) == 2:
            easy = lambda t: t in FUNC or 0 < ranks.get(t, 0) <= 1500
            if easy(toks[0]) and easy(toks[1]) and phrase_use[w] < 2:
                continue
        phrases[w] = entry + (phrase_use[w], int(literal_of[w]))

    examples = []
    for term in list(words) + [a for a in adjectives if a not in words] + list(phrases):
        for n, (_, sid) in enumerate(sorted(best.get(term, ()), reverse=True)):
            examples.append((term, n, text_of[sid], zh_of.get(sid, "")))

    if os.path.exists(dst):
        os.remove(dst)
    db = sqlite3.connect(dst)
    db.executescript(
        """
        CREATE TABLE words(word TEXT PRIMARY KEY, phonetic TEXT, zh TEXT NOT NULL, rank INTEGER, tags TEXT) WITHOUT ROWID;
        CREATE TABLE forms(form TEXT PRIMARY KEY, lemma TEXT NOT NULL) WITHOUT ROWID;
        CREATE TABLE phrases(phrase TEXT PRIMARY KEY, first TEXT NOT NULL, zh TEXT NOT NULL, ntok INTEGER NOT NULL,
                              freq INTEGER NOT NULL DEFAULT 0, literal INTEGER NOT NULL DEFAULT 0) WITHOUT ROWID;
        CREATE INDEX phrases_first ON phrases(first);
        CREATE TABLE examples(term TEXT NOT NULL, n INTEGER NOT NULL, en TEXT NOT NULL, zh TEXT NOT NULL,
                              PRIMARY KEY(term, n)) WITHOUT ROWID;
        CREATE TABLE adjectives(form TEXT PRIMARY KEY, phonetic TEXT, zh TEXT NOT NULL) WITHOUT ROWID;
        CREATE TABLE names(form TEXT PRIMARY KEY) WITHOUT ROWID;
        CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT) WITHOUT ROWID;
        """
    )
    db.executemany("INSERT INTO words VALUES (?,?,?,?,?)", words.values())
    db.executemany("INSERT INTO forms VALUES (?,?)", forms.items())
    db.executemany("INSERT INTO phrases VALUES (?,?,?,?,?,?)", phrases.values())
    db.executemany("INSERT INTO examples VALUES (?,?,?,?)", examples)
    db.executemany("INSERT INTO adjectives VALUES (?,?,?)", adjectives.values())
    db.executemany("INSERT INTO names VALUES (?)", [(f,) for f in sorted(names) if f in words or f in forms])
    db.executemany("INSERT INTO meta VALUES (?,?)", [
        ("source", "ECDICT by skywind3000, MIT License, https://github.com/skywind3000/ECDICT"),
        ("examples", "Example sentences from Tatoeba (https://tatoeba.org), CC BY 2.0 FR"),
        ("version", "3"),
    ])
    db.commit()
    db.execute("VACUUM")
    db.close()
    with_ex = len({e[0] for e in examples})
    print(f"words={len(words)} forms={len(forms)} phrases={len(phrases)} adjectives={len(adjectives)} "
          f"terms_with_examples={with_ex} examples={len(examples)} size={os.path.getsize(dst)/1e6:.1f} MB")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3])
