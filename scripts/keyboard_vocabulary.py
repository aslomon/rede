"""Build the small on-device vocabulary from an explicitly supplied Tatoeba German export.

Usage: python3 scripts/keyboard_vocabulary.py /path/to/deu_sentences_detailed.tsv.bz2
The input is never bundled. Order is the frequency signal. Only short word lists
and frequent continuations survive. All prediction thresholds are applied at runtime.
"""
import bz2
from collections import Counter, defaultdict
import hashlib
import math
from pathlib import Path
import re
import sys

OUTPUT = Path(__file__).resolve().parents[1] / "RedePhone" / "Shared" / "Vocabulary"
TOKEN = re.compile(r"[A-Za-zÄÖÜäöüßẞ]+|[^\s]")
# Avoid corpus protagonists, fill sounds, domain tokens and unwanted automatic suggestions.
EXCLUDE = set("""
tom mary maria johannes hans fritz john peter bernd toms marias marie marys lisa boston tokio
tatoeba französisch englisch esperanto japan japanisch paris deutschland australien
äh hmm hm oh ah ha ups naja www http https com html daß
""".split())
SENSITIVE = ("arsch", "idiot", "dumm", "scheiß", "scheiss", "verdammt", "sex", "fick", "hure",
             "töt", "mord", "schwanz", "wichs", "hass", "nazi", "krieg", "blöd", "vergewalt",
             "sterb", "tot", "tod", "piss", "blut", "waffe")


def phrases(sentence):
    recent = []
    for token in TOKEN.findall(sentence):
        if not token.isalpha() or not 2 <= len(token) <= 27:
            recent.clear()
            continue
        key = token.lower()
        if key in EXCLUDE or any(part in key for part in SENSITIVE):
            recent.clear()
            continue
        yield tuple(recent), key, token
        recent = recent[-1:] + [key]


def counts(path):
    frequency, nouns, authors = Counter(), Counter(), Counter()
    continuations = defaultdict(Counter)
    with bz2.open(path, 'rt', encoding="utf-8") as source:
        for record in source:
            columns = record.rstrip("\r\n").split("\t")
            if len(columns) != 6 or columns[1] != "deu" or columns[3] in ("", "\\N"):
                continue
            authors[columns[3]] += 1
            for previous, word, original in phrases(columns[2]):
                frequency[word] += 1
                if previous:
                    nouns[word] += 1 if original.istitle() else -1
                    continuations[previous[-1]][word] += 1
                if len(previous) == 2:
                    continuations[" ".join(previous)][word] += 1
    return frequency, nouns, continuations, authors


def save_vocabulary(frequency, nouns, continuations):
    words = [key for key, count in frequency.most_common(26000) if count >= 8]
    vocab = {key: key.capitalize() if nouns[key] >= 3 else key for key in words}
    rows = []
    for prefix, following in continuations.items():
        minimum = 5 if " " in prefix else 7
        choices = [vocab[w] for w, count in following.most_common(12) if w in vocab and count >= minimum]
        if choices and sum(following.values()) >= 18:
            rows.append((sum(following.values()), prefix + "\t" + " ".join(choices)))
    rows.sort(reverse=True)
    (OUTPUT / "GermanVocabulary.txt").write_text("\n".join(vocab.values()) + "\n", encoding="utf-8")
    (OUTPUT / "GermanPhrases.txt").write_text("\n".join(line for _, line in rows[:16000]) + "\n", encoding="utf-8")
    print(len(vocab), "words,", min(len(rows), 16000), "contexts")


def save_touches(frequency):
    """Encode local log probabilities. A missing continuation has a score of zero."""
    distribution = defaultdict(Counter)
    for word, count in frequency.items():
        if count < 4:
            continue
        # Damping keeps common inflections from overwhelming productive compounds.
        weight = math.sqrt(count)
        for index in range(1, len(word)):
            if count >= 8 and index <= 16:
                distribution[word[:index]][word[index]] += weight
            for length in (2, 3):
                if index > length:
                    distribution["~" + word[index-length:index]][word[index]] += weight
    records = []
    for prefix, choices in distribution.items():
        total = sum(choices.values())
        if total < 3 or (prefix.startswith("~") and total < 20):
            continue
        scores = [(letter, round(9 + math.log2(weight / total))) for letter, weight in choices.most_common()]
        encoded = "".join(letter + str(score) for letter, score in scores if score >= 1)
        records.append(prefix + "\t" + encoded)
    (OUTPUT / "GermanTouches.txt").write_text("\n".join(sorted(records)) + "\n", encoding="utf-8")
    print(len(records), "letter distributions")


def save_credits(path, authors):
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    header = f"""German keyboard frequency tables · rede
Generated from {sum(authors.values())} German sentences by the Tatoeba contributors below.
Source https://downloads.tatoeba.org/exports/per_language/deu/deu_sentences_detailed.tsv.bz2
Source SHA-256 {digest}
Creative Commons Attribution 2.0 France https://creativecommons.org/licenses/by/2.0/fr/
Terms https://tatoeba.org/en/terms_of_use
Adaptation by rede. Text tokenized, filtered, counted and reduced to ranked words,
frequent continuations and letter statistics. No original sentences or audio are distributed.

Tatoeba contributor names
"""
    (OUTPUT / "GermanVocabularyCredits.txt").write_text(header + ", ".join(sorted(authors)) + "\n", encoding="utf-8")
    print(sum(authors.values()), "source sentences,", len(authors), "contributors")


if __name__ == "__main__":
    source = Path(sys.argv[1])
    OUTPUT.mkdir(parents=True, exist_ok=True)
    frequency, nouns, continuations, authors = counts(source)
    save_vocabulary(frequency, nouns, continuations)
    save_touches(frequency)
    save_credits(source, authors)
