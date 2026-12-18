/// A short-context heuristic for German spelling. The weights express confidence, not frequency.
struct GermanLetterContext: Equatable, Sendable {
  private struct Rule: Equatable, Sendable {
    let preferred: String
    let alternatives: String
    let weight: Int

    init(_ preferred: String, _ alternatives: String = "", weight: Int = 5) {
      self.preferred = preferred
      self.alternatives = alternatives
      self.weight = weight
    }

    func score(_ letter: Character) -> Int {
      if preferred.contains(letter) { return weight }
      if alternatives.contains(letter) { return min(2, weight - 1) }
      return 0
    }
  }

  private let last: Rule?
  private let pair: Rule?
  private let triple: Rule?

  init(prefix: String) {
    let suffix = String(prefix.suffix(3)).lowercased()
    last = suffix.last.flatMap { Self.single[$0] }
    pair = Self.pairs[String(suffix.suffix(2))]
    triple = Self.triples[suffix]
  }

  func score(_ letter: Character) -> Int {
    max(last?.score(letter) ?? 0, pair?.score(letter) ?? 0, triple?.score(letter) ?? 0)
  }

  static let alphabet = Set("abcdefghijklmnopqrstuvwxyzäöüß")

  private static let single: [Character: Rule] = [
    "a": Rule("nurs", "bcdflmtw", weight: 2), "b": Rule("e", "alorüi", weight: 2),
    "c": Rule("hk", "aeilo", weight: 3), "d": Rule("ei", "aorü", weight: 2),
    "e": Rule("nrisl", "bcdfghmptuw", weight: 2), "f": Rule("erl", "faiouü", weight: 2),
    "g": Rule("er", "ailouü", weight: 2), "h": Rule("e", "airlnot", weight: 2),
    "i": Rule("nesc", "dlmrt", weight: 2), "j": Rule("aeu", "io", weight: 2),
    "k": Rule("ealr", "iouü", weight: 2), "l": Rule("ei", "aälmotü", weight: 2),
    "m": Rule("eai", "mopü", weight: 2), "n": Rule("deg", "achiktz", weight: 2),
    "o": Rule("enrs", "bchflmtw", weight: 2), "p": Rule("rle", "aifopuü", weight: 2),
    "q": Rule("u", weight: 5), "r": Rule("ei", "abcdfgklmnostuüzw", weight: 2),
    "s": Rule("ct", "aeipouüswz", weight: 3), "t": Rule("er", "ahiloruwz", weight: 2),
    "u": Rule("nrs", "bcdefghlmtß", weight: 2), "v": Rule("eo", "ailr", weight: 2),
    "w": Rule("ei", "aäorü", weight: 2), "x": Rule("it", "aeop", weight: 2),
    "y": Rule("st", "np", weight: 2), "z": Rule("ue", "aiwäöü", weight: 2),
    "ä": Rule("hnr", "cglmstß", weight: 2), "ö": Rule("hnr", "cflstß", weight: 2),
    "ü": Rule("br", "cdfghlmnstß", weight: 2), "ß": Rule("e", "ait", weight: 3)
  ]

  private static let pairs: [String: Rule] = [
    "ab": Rule("eg", "bdhilswz", weight: 3), "an": Rule("dg", "befklnpstzw", weight: 3),
    "au": Rule("fs", "bcemprtvß", weight: 4), "be": Rule("rs", "adegiklnstuvzw", weight: 3),
    "br": Rule("aei", "ouü", weight: 3), "ch": Rule("te", "ailnrsu", weight: 4),
    "ck": Rule("e", "abhlstu", weight: 4), "ei": Rule("n", "bcdfghklmrstß", weight: 4),
    "er": Rule("e", "bdfgiklmnoprstuvwz", weight: 3), "eu": Rule("te", "bcdflnrs", weight: 4),
    "fr": Rule("eiü", "aos", weight: 3), "ge": Rule("n", "abdfghiklmorstw", weight: 3),
    "ha": Rule("bln", "cfhkmrstuw", weight: 3), "he": Rule("in", "bflmrsu", weight: 3),
    "ic": Rule("h", "ekos", weight: 5), "ie": Rule("nrs", "bdfghlmstz", weight: 3),
    "ig": Rule("e", "klst", weight: 4), "in": Rule("deg", "abklmnopszt", weight: 3),
    "ll": Rule("e", "aisötu", weight: 3), "nd": Rule("e", "ailorsuw", weight: 4),
    "ng": Rule("e", "ailorsuw", weight: 3), "pf": Rule("e", "ailorsut", weight: 4),
    "ph": Rule("aoi", "ärey", weight: 3), "qu": Rule("aei", "or", weight: 4),
    "rz": Rule("e", "tu", weight: 4), "sc": Rule("h", "aeiors", weight: 6),
    "sp": Rule("r", "aeiloruäü", weight: 3), "ss": Rule("e", "aiklotu", weight: 4),
    "st": Rule("e", "adifloruäöü", weight: 3), "th": Rule("e", "ailoruy", weight: 3),
    "ti": Rule("og", "aefklnrsv", weight: 3), "tz": Rule("e", "ailostu", weight: 4),
    "un": Rule("dg", "abefiklmnoprstvwz", weight: 4), "ur": Rule("c", "abefgiklmnorstwz", weight: 3),
    "vo": Rule("rn", "glst", weight: 4), "wi": Rule("er", "dkns", weight: 4),
    "zw": Rule("ei", "aö", weight: 4), "üc": Rule("k", "h", weight: 5),
    "äu": Rule("fs", "bclmnrt", weight: 4), "öh": Rule("nr", "elt", weight: 4)
  ]

  private static let triples: [String: Rule] = [
    "anf": Rule("a", "eräü", weight: 5),
    "auf": Rule("", "abdefghiklmnoprstuvwz"),
    "aus": Rule("", "abdefghiklmnoprstuvwz"),
    "bet": Rule("er", "aioäö", weight: 4),
    "dei": Rule("n", "cs", weight: 5),
    "eck": Rule("e", "glnst", weight: 5),
    "eig": Rule("en", "ls", weight: 5),
    "ein": Rule("", "abdefghiklmnopqrstuvwz"),
    "ent": Rule("", "abdefghiklmnoprstuvwz"),
    "erz": Rule("ä", "eitu", weight: 4),
    "fre": Rule("iu", "ms", weight: 5),
    "ger": Rule("en", "abdiostü", weight: 4),
    "ges": Rule("ct", "aehiosuü", weight: 5),
    "hei": Rule("tß", "dlmsz", weight: 5),
    "hin": Rule("", "abdefgklmnoprstuwz"),
    "ing": Rule("e", "ilostu", weight: 4),
    "kei": Rule("n", "lmtß", weight: 5),
    "lic": Rule("h", weight: 6),
    "lie": Rule("bg", "dfhns", weight: 4),
    "mäß": Rule("i", "e", weight: 5),
    "mei": Rule("ns", "dlr", weight: 4),
    "mit": Rule("", "abdefghiklmnoprstuvwz"),
    "nic": Rule("h", "ko", weight: 6),
    "rie": Rule("bg", "dfmnsvz", weight: 4),
    "sch": Rule("", "aeilmnoruwyäöü"),
    "sei": Rule("nt", "dlms", weight: 5),
    "sta": Rule("nrt", "bcdfhlmuk", weight: 4),
    "tec": Rule("h", "k", weight: 5),
    "ver": Rule("", "abcdefghijklmnoprstuwzäöü"),
    "vor": Rule("", "abdefghiklmnoprstuwz"),
    "wei": Rule("st", "bcdglnß", weight: 4),
    "wün": Rule("s", "d", weight: 5),
    "zei": Rule("t", "cglns", weight: 5)
  ]
}
