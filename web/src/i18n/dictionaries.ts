import "server-only";
import type { Locale } from "@/lib/site";

/* ------------------------------------------------------------------ *
 * rede content — German is the source of truth (rede-voice: lowercase,
 * young, honest). English mirrors it. Eigennamen (OpenAI, Whisper,
 * macOS, GGUF, ⌘) keep their casing.
 * ------------------------------------------------------------------ */

const de = {
  nav: {
    features: "was es kann",
    how: "so läufts",
    privacy: "privat",
    docs: "doku",
    download: "laden",
  },
  hero: {
    eyebrow: "macos menüleisten-app",
    titleLead: "einfach reden.",
    titleAccent: "der rest passiert.",
    sub: "rede sitzt in deiner menüleiste. hotkey drücken, sprechen, loslassen — und dein text steht da. sauberer formuliert, ruhiger im ton, oder einfach roh getippt. du entscheidest.",
    ctaPrimary: "rede laden",
    ctaSecondary: "auf github ansehen",
    smallprint:
      "für macOS. lokale spracherkennung und lokales umschreiben auf deinem mac — oder online mit deinem eigenen OpenAI-key. kein konto, kein hosted backend, keine telemetrie.",
    badgeLive: "ich hör zu",
  },
  modes: {
    heading: "ein modus pro aufgabe.",
    sub: "jeder modus hat seinen eigenen hotkey und sein eigenes modell — von rohem diktat bis zur fertig formulierten mail. nimm nur, was du brauchst.",
    items: [
      {
        key: "diktat",
        accent: "var(--color-mode-diktat)",
        name: "Diktat",
        tagline: "sprache rein. text raus.",
        desc: "transkription über den weg, den du gewählt hast: online über OpenAI, unter lokal · sicher auf deinem mac. lange gedanken landen direkt als sauberer text — auf wunsch liest du schon beim sprechen in der pille mit.",
      },
      {
        key: "lokal",
        accent: "var(--color-mode-lokal)",
        name: "Zusatz-Diktat",
        tagline: "ein weiterer hotkey. gleicher weg.",
        desc: "ein zusätzlicher diktier-hotkey (fn + Shift + Ctrl), früher „Diktat lokal“ genannt. er arbeitet wie Diktat und folgt deiner globalen wahl: online über OpenAI, unter lokal · sicher mit deiner lokalen engine auf deinem mac. einen eigenen nur-lokal-hotkey gibt es nicht — soll nichts an OpenAI gehen, stell verarbeitung auf lokal · sicher. bestehende modi, hotkeys und namen bleiben unverändert.",
      },
      {
        key: "email",
        accent: "var(--color-mode-text)",
        name: "E-Mail",
        tagline: "diktiert, fertig formuliert.",
        desc: "sag grob, was rein soll — rede macht eine klar strukturierte mail daraus, erkennt Sie/Du und kann kontext aus dem feld nutzen. in Apple Mail optional auch die geöffnete unterhaltung.",
      },
      {
        key: "prompt",
        accent: "var(--color-mode-dampf)",
        name: "Prompt",
        tagline: "gesprochen, sauber geprompted.",
        desc: "diktier deine task — rede formt daraus einen präzisen prompt für KI-coding-agents wie Claude Code oder Codex. rede soll nichts dazudichten.",
      },
      {
        key: "social",
        accent: "var(--color-mode-emoji)",
        name: "Social",
        tagline: "text rein. emojis dazu.",
        desc: "dein gesprochener text wird zum social-post mit passenden emojis — dichte von wenig bis viel einstellbar.",
      },
    ],
  },
  how: {
    heading: "so läufts",
    sub: "drei schritte, dann gehört es zur muskelerinnerung.",
    steps: [
      {
        n: "01",
        title: "hotkey drücken",
        desc: "egal in welcher app — das globale kürzel startet rede sofort. halten oder umschalten, wie du magst.",
      },
      {
        n: "02",
        title: "einfach reden",
        desc: "die schwebende pille zeigt dir, dass zugehört wird. mit live-text (optional — online von OpenAI, unter lokal · sicher auf deinem mac) liest du schon beim sprechen mit. lass los, wenn du fertig bist.",
      },
      {
        n: "03",
        title: "text ist da",
        desc: "rede fügt den text direkt ins aktive feld ein; zur sicherheit bleibt er auch in der zwischenablage. in den umschreib-modi kann automatik (optional) vorher erkennen, ob dein diktat eine mail oder ein ki-prompt ist.",
      },
    ],
  },
  privacy: {
    heading: "ehrlich, was wohin geht",
    sub: "datenschutz ist kein marketing-feature. hier die nüchterne wahrheit:",
    columns: [
      {
        key: "local",
        tone: "lime",
        label: "lokal",
        title: "bleibt auf deinem mac",
        points: [
          "unter lokal · sicher laufen lokale transkription (Whisper, Apple Speech oder Moonshine) und lokales umschreiben + embeddings (gebündeltes llama.cpp auf 127.0.0.1) komplett auf deinem mac",
          "im sicheren lokalmodus gehen diktat-audio und -text nicht an OpenAI. live-text läuft dort lokal — OpenAI-live-text und automatik sind aus und öffnen keine verbindung",
          "online und lokal schließen sich aus: rede fällt bei einem fehler nie still von lokal auf OpenAI zurück. gespeicherte einstellungen der anderen seite bleiben erhalten und wirken erst nach dem umschalten",
          "kontext, memory und gespeicherte Mail-verläufe nutzt im sicheren lokalmodus nur das lokale modell",
          "Mail-verläufe speichert rede nur, wenn du es eigens einschaltest: private dateien auf deinem mac, ohne ablauf, bis du sie in den papierkorb legst",
          "kein hosted rede-backend, kein konto, keine telemetrie",
          "temporäre audiodateien räumt rede nach der verarbeitung oder beim abbrechen weg — es versucht das bei jedem lauf",
          "update-prüfung (GitHub) und modell-downloads (Hugging Face, Moonshine, Apple) bleiben möglich, tragen aber keine inhalte",
        ],
      },
      {
        key: "online",
        tone: "violet",
        label: "online",
        title: "geht direkt zu OpenAI",
        points: [
          "ist online gewählt, schickt rede audio und text direkt an OpenAI — für transkription, live-text und umschreiben, mit deinem eigenen key. nichts läuft dann stattdessen auf einer lokalen engine",
          "der key liegt nur in der macOS-keychain; es gibt keinen proxy und keinen zwischenspeicher auf unserer seite",
          "memory, vokabular, kontext aus der app und — wenn du es einschaltest — gespeicherte Mail-verläufe liegen lokal. nutzt ein modus sie beim online-umschreiben, gehen die passenden teile mit in die anfrage (der kontext ist auf 96.000 zeichen begrenzt)",
          "OpenAI-live-text (optional, standardmäßig aus) sendet audio schon beim sprechen. abbrechen stoppt das weitere senden — schon gesendetes audio lässt sich nicht zurückholen",
          "automatik (optional, standardmäßig aus) schickt einen begrenzten ausschnitt zur zweckerkennung — nie aus passwortfeldern",
          "wie lange OpenAI anfragen aufbewahrt, steuert rede nicht",
          "für sensibles: nutz den lokalmodus oder prüf vorher, was du sendest",
        ],
      },
    ],
  },
  shots: {
    heading: "ein blick rein",
    sub: "echte screenshots aus einer früheren version — die oberfläche hat sich inzwischen weiterentwickelt. die karte für lokale spracherkennung und die memory- und mail-schalter fehlen hier noch.",
    items: [
      {
        src: "/screenshots/menubar.png",
        caption: "die menüleisten-pille im einsatz",
      },
      {
        src: "/screenshots/modes.png",
        caption: "modi konfigurieren — name, kürzel, modell",
      },
      {
        src: "/screenshots/local-models.png",
        caption: "modelle an einem ort verwalten",
      },
    ],
  },
  download: {
    heading: "lass uns reden.",
    sub: "lade rede, gib ihm den hotkey deiner wahl und sprich los.",
    requirement:
      "für macOS 14+ · .zip · lokal signiert, nicht notarisiert · updates über Sparkle",
    cta: "rede laden",
    secondary: "quellcode auf github",
    development: "neu im quellcode",
    note: "version 1.2.0 (build 7) für macOS. open source unter MIT-lizenz. fragt macOS beim ersten start nach, wähle unter datenschutz & sicherheit „trotzdem öffnen“. experimentell — schau vor sensibler nutzung selbst drüber.",
  },
  footer: {
    tagline: "voice-first. lokal-first. ehrlich.",
    builtWith: "eine native macOS-menüleisten-app.",
    cols: {
      product: "produkt",
      resources: "ressourcen",
      legal: "rechtliches",
    },
    links: {
      features: "was es kann",
      download: "laden",
      docs: "doku",
      github: "github",
      changelog: "changelog",
      privacy: "datenschutz",
      imprint: "impressum",
    },
    rights: "kein konto. kein backend. nur dein mac und deine stimme.",
  },
  docs: {
    title: "doku",
    sub: "kurz und konkret. alles, was du fürs erste einrichten brauchst.",
    tocLabel: "themen",
    nav: {
      index: "übersicht",
      setup: "einrichten",
      hotkeys: "tastenkürzel",
      openai: "OpenAI, kontext & memory",
      local: "lokale modelle",
    },
    backToDocs: "zurück zur doku",
    pages: {
      index: {
        title: "loslegen mit rede",
        intro:
          "rede ist eine menüleisten-app für macOS. du brauchst keinen account — nur die app, die nötigen rechte und entweder einen OpenAI-key oder lokale modelle. starte mit dem einrichten. in version 1.2.0 kannst du lokal diktieren, kontext aus der aktiven app nutzen und Apple Mail bei bedarf anbinden.",
        cards: [
          {
            to: "setup",
            title: "einrichten",
            desc: "installation, rechte, der erste durchlauf und neuerungen im quellcode.",
          },
          {
            to: "hotkeys",
            title: "tastenkürzel",
            desc: "globale kürzel pro modus, halten vs. umschalten.",
          },
          {
            to: "openai",
            title: "OpenAI, kontext & memory",
            desc: "eigener key, live-text, automatik — und wie kontext, memory und die Apple-Mail-anbindung arbeiten.",
          },
          {
            to: "local",
            title: "lokale modelle",
            desc: "Whisper, Apple Speech, Moonshine und llama.cpp unter lokal · sicher nutzen — dein diktat bleibt auf dem mac.",
          },
        ],
      },
      setup: {
        development: {
          title: "neu im quellcode",
          intro: "diese änderungen sind im entwicklungsstand auf GitHub (main). der veröffentlichte download ist rede 1.2.0 (build 7).",
          blocks: [
            {
              h: "audiodateien in Kurzbefehlen transkribieren",
              p: "suche in der macOS-app Kurzbefehle nach „Audiodatei transkribieren“ von rede. übergib eine audiodatei aus dem vorherigen schritt. die aktion gibt text an den nächsten schritt zurück und lässt deine originaldatei unverändert. mit lokal · sicher verarbeitet rede die datei auf deinem mac. mit online · OpenAI sendet rede eine audiokopie zur transkription an OpenAI.",
            },
            {
              h: "bei hängendem online-live-text schneller weiter",
              p: "fehlt beim loslassen noch die bestätigung der live-verbindung, wartet rede darauf höchstens eine viertelsekunde und nutzt dann die gespeicherte aufnahme für die online-transkription.",
            },
            {
              h: "Whisper für offline-diktate vorbereiten",
              p: "beim installieren oder reparieren eines unterstützten Whisper-modells legt rede auch die benötigten textdateien lokal ab. fehlen diese dateien bei einer bestehenden installation, zeigt rede das an. für die reparatur brauchst du einmal internet.",
            },
            {
              h: "gelöschtes gedächtnis bleibt gelöscht",
              p: "wenn du das schreibgedächtnis löschst, kann eine bereits laufende analyse die gelöschten daten nicht wieder eintragen.",
            },
          ],
        },
        title: "einrichten",
        blocks: [
          {
            h: "1 · installieren",
            p: "lade die aktuelle .zip von der github-release-seite, entpacke sie und zieh rede in den programme-ordner. beim ersten start landet es als symbol in der menüleiste — kein dock-fenster. die app ist mit einem lokalen zertifikat signiert, aber nicht von Apple notarisiert: fragt macOS beim ersten öffnen nach, wähle in den systemeinstellungen unter datenschutz & sicherheit „trotzdem öffnen“. das ist kein Developer-ID-vertrauen.",
          },
          {
            h: "2 · rechte geben",
            p: "rede braucht das mikrofon (zum aufnehmen) und die bedienungshilfen (für globale hotkeys, das einfügen in andere apps und das lesen von kontext). der onboarding-assistent führt dich da durch. nur wenn du die optionale Apple-Mail-anbindung einschaltest, fragt macOS zusätzlich nach der automation-berechtigung für Mail — und nur dann.",
          },
          {
            h: "3 · verarbeitung wählen",
            p: "entscheide dich im modelle-tab für einen weg: online oder lokal · sicher. beides schließt sich aus. online: spracherkennung, live-text und umschreiben laufen alle über OpenAI. lokal · sicher: alles läuft auf deinem mac (lokale spracherkennung + llama.cpp), nichts geht an OpenAI. die wahl gilt für alle umschreib-modi, auch eigene. der zusätzliche diktier-hotkey (fn + Shift + Ctrl, früher „Diktat lokal“) folgt dieser wahl wie jedes diktat — einen nur-lokal-hotkey gibt es nicht. welche lokale spracherkennung läuft — Whisper (standard), Apple Speech oder Moonshine —, wählst du unter lokal · sicher in der karte „lokale spracherkennung“; die wahl allein lädt nichts. gespeicherte einstellungen der anderen seite bleiben erhalten und wirken erst nach dem umschalten.",
          },
          {
            h: "4 · erster test",
            p: "der assistent hat einen sicheren test-schritt: sprich kurz rein, ohne dass irgendwo automatisch eingefügt wird. wenn der text erscheint, sitzt alles.",
          },
          {
            h: "5 · updates",
            p: "rede prüft einmal täglich bei GitHub auf neue versionen und lädt sie standardmäßig im hintergrund, damit sie beim beenden installiert werden — ein laufendes diktat unterbricht das nicht. beides schaltest du im tab app unter updates ein oder aus; was du dort schon eingestellt hast, bleibt. dabei geht nur eine normale https-anfrage mit app und version raus, keine inhalte.",
          },
        ],
      },
      hotkeys: {
        title: "tastenkürzel",
        blocks: [
          {
            h: "ein kürzel pro modus",
            p: "jeder der fünf modi hat seinen eigenen globalen hotkey. du legst ihn im modi-tab über den recorder fest: feld antippen, kombination drücken, übernehmen.",
          },
          {
            h: "halten oder umschalten",
            p: "halten = aufnahme läuft, solange du die taste drückst. umschalten = einmal drücken startet, nochmal drücken stoppt. die entscheidung triffst du global im modi-tab, karte „aufnahme & tastenkürzel“, oder im onboarding.",
          },
          {
            h: "abbrechen",
            p: "esc — oder das ✕ in der pille — bricht einen laufenden diktatlauf ab: nichts wird eingefügt, das ergebnis wird verworfen. was schon an OpenAI gesendet wurde, lässt sich nicht zurückholen; bei OpenAI-live-text ist das audio, das du bis dahin gesprochen hast. lokaler live-text sendet nichts.",
          },
        ],
      },
      openai: {
        title: "OpenAI, kontext & memory",
        blocks: [
          {
            h: "warum dein eigener key",
            p: "rede hat kein hosted backend. ist online gewählt, sprechen spracherkennung, live-text und umschreiben direkt mit OpenAI — abgerechnet über deinen eigenen key. ein ChatGPT-abo reicht dafür nicht, du brauchst einen platform-key.",
          },
          {
            h: "wo du ihn herbekommst",
            p: "auf platform.openai.com einloggen, unter „API keys“ einen neuen schlüssel erstellen und kopieren. in rede fügst du ihn im fenster „modelle“ ein (das öffnest du im modelle-tab mit „modelle öffnen“; das key-feld erscheint bei online) — er landet nur in der macOS-keychain.",
          },
          {
            h: "kosten",
            p: "du zahlst nutzungsbasiert direkt an OpenAI — fürs transkribieren, fürs umschreiben und für die optionalen online-extras. die genauen preise stehen auf der OpenAI-preisseite.",
          },
          {
            h: "modell & denkaufwand",
            p: "neue umschreib-modi starten mit GPT-6 Luna, dem empfohlenen standard. pro modus kannst du ein anderes OpenAI-modell wählen. GPT-6.1 Sol ist die zweite kuratierte wahl, optional pro modus: bei Sol sendet rede keinen denkaufwand und es gilt der OpenAI-standard, solange du keinen gewählt hast; sobald du einen wählst, sendet rede genau diesen. bei Luna gibt es zusätzlich den denkaufwand: aus ist der standard, mittel, hoch und sehr hoch lassen das modell länger nachdenken — dein text kommt dann später. bestehende modi wechselt rede nie von selbst; im fenster „modelle“ erscheint nur ein angebot, das du auch ablehnen kannst.",
          },
          {
            h: "live-text beim sprechen (OpenAI)",
            p: "im fenster „modelle“ unter online-extras kannst du live-text einschalten (standardmäßig aus). dann geht dein audio schon während du sprichst an OpenAI, und die pille zeigt den text mit: gesicherte wörter kräftig, noch änderbare leiser. eingefügt wird erst am ende, wie immer. klappt live mal nicht, transkribiert rede die aufnahme danach wie gewohnt über OpenAI — nie auf einer lokalen engine. abbrechen stoppt das weitere senden — schon gesendetes audio lässt sich nicht zurückholen. die online-extras gibt es nur bei online; im sicheren lokalmodus ist dieser OpenAI-live-text aus. live-text lokal — erkannt auf deinem mac, ohne OpenAI — ist ein eigener schalter und gilt nur im sicheren lokalmodus (siehe „lokale modelle“).",
          },
          {
            h: "automatik: zweck erkennen",
            p: "automatik (ebenfalls standardmäßig aus) erkennt, wofür dein diktat gedacht ist — mail, anweisung an eine KI oder etwas anderes — und passt das umschreiben daran an: bei einer mail gibt es klar gegliederte absätze, bei einem ki-prompt eine präzise anweisung. ton und emoji-einstellungen deines modus bleiben, und welcher modus läuft, ändert sich nie. einschalten (nur bei online): erst im fenster „modelle“ unter online-extras, dann pro modus „zweck automatisch erkennen“. das gibt es nur in modi mit umschreib-schritt, nie im reinen diktat. unter dem ergebnis steht kurz, was passiert ist.",
          },
          {
            h: "automatik: was gesendet wird",
            p: "für die erkennung geht ein begrenzter ausschnitt an OpenAI: bis zu 2.000 zeichen diktat, 800 zeichen markierter text, 800 zeichen aus dem aktuellen feld (eigener schalter) und der app-name, insgesamt höchstens 4.000 zeichen. nie screenshots, fenstertitel, dateien oder passwortfelder. der größere umschreib-kontext und geöffnete mail-verläufe gehören nie dazu. ist die erkennung unsicher, das diktat zu kurz oder OpenAI nach 2,5 sekunden noch nicht fertig, läuft alles wie ohne automatik. sie ist ein hilfsmittel, keine garantie.",
          },
          {
            h: "kontext in allen apps",
            p: "beim umschreiben nutzt rede, was du freigibst: das aktuelle feld und deine markierung — und, wo die app es über die bedienungshilfen hergibt, das nächstgelegene dokument oder den artikel um deinen cursor. gelesen wird bis zu 128.000 zeichen; daraus wählt rede die relevantesten teile: online höchstens 96.000 zeichen, lokal nur so viel, wie das lokale modell wirklich verarbeitet. nie ein screenshot deines desktops, keine seitenleisten, feeds, navigation oder passwortfelder; rede ändert nichts an der anderen app. gibt eine app nichts her, bleibt es ehrlich bei feld und markierung. das gilt für alle apps, nicht nur für Apple Mail — aber ohne versprechen auf vollen kontext überall: für Word, Pages und Electron-apps ist die logik bisher nur gegen testdaten geprüft, nicht gegen die echten apps. pro modus schaltest du das lesen des feldes ein; die übersicht im fenster „gedächtnis & privatsphäre“ sagt für deinen aktiven weg, wohin der gelesene text geht: online mit der anfrage an OpenAI, unter lokal · sicher nur auf deinem mac.",
          },
          {
            h: "memory in allen apps",
            p: "memory ist opt-in und liegt lokal. dein vokabular hilft in jeder app, nicht nur in der mail. dazu kommen passende frühere, von rede erzeugte formulierungen aus all deinen gewöhnlichen zielen (mail, chat, dokument), nicht nur aus derselben art von text; prompt- und code-ziele bekommen nie fakten aus mails. diese liste erzeugter formulierungen behält höchstens 30 tage und 300 einträge. roher text aus beliebigen dokumenten oder webseiten wird nicht dauerhaft gespeichert. nutzt ein online-modus memory, gehen die passenden begriffe und ausschnitte mit in die anfrage an OpenAI; im sicheren lokalmodus bleiben sie auf dem mac.",
          },
          {
            h: "Apple Mail: tiefere anbindung (optional)",
            p: "zusätzlich zum allgemeinen kontext gibt es eine eigene Apple-Mail-anbindung. sie ist standardmäßig aus: erst wenn du sie einschaltest (Mail muss laufen), fragt macOS nach der automation-berechtigung — der einzige moment, in dem rede danach fragt. danach liest rede nur beim start eines diktats, nur im vordersten Mail-fenster und nur lesend: die ausgewählten nachrichten und die damit über message-id, references und in-reply-to verknüpften sichtbaren nachrichten — erst kopfzeilen, dann nur die texte verknüpfter nachrichten. kein mitlesen im hintergrund, kein durchsuchen der mailbox, keine anhänge, kein quelltext, nie der text deines entwurfs. verweigerst du den zugriff, fällt rede auf das feld zurück und sagt das.",
          },
          {
            h: "Apple Mail: grenzen",
            p: "bei einer antwort gleicht rede betreff, teilnehmer und zitat ab — das bleibt eine vermutung, kein beweis. höchstens 200 nachrichten, 200.000 zeichen je nachricht, 2 mio. zeichen insgesamt und 3 sekunden; beim umschreiben kommt ein kleineres, nach relevanz gewähltes paket an. ein geschlossener satz an verweisen heißt nicht, dass der verlauf vollständig oder der neueste ist — antworten, die du nicht geöffnet hast, kann rede nicht sehen. die automatik-erkennung behält ihren kleinen ausschnitt; ein mail-verlauf geht nie dorthin.",
          },
          {
            h: "Mail-verläufe lokal speichern (optional)",
            p: "ein zweiter, getrennter schalter, ebenfalls aus. nur wenn er an ist, behält rede die roh-texte der Mail-verläufe, die du geöffnet hattest, als private dateien in deinem benutzerverzeichnis. sie laufen nicht ab; sie verschwinden erst, wenn du sie in den papierkorb legst. bei 2 GB oder 20.000 verläufen pausiert das speichern, vorhandenes bleibt. im fenster „gedächtnis & privatsphäre“ (reiter gedächtnis) legst du verläufe einzeln in den papierkorb und holst sie zurück oder entfernst alle nach bestätigung — auch bei ausgeschaltetem speichern, und das schaltet das speichern nicht wieder ein. entwürfe und anhänge speichert rede nie. die liste erzeugter formulierungen (30 tage, 300 einträge) bleibt davon getrennt. lokal gespeichert heißt nicht „nie gesendet“: nutzt ein online-modus den verlauf, geht der passende kontext mit an OpenAI; im sicheren lokalmodus bleibt er auf dem mac. das nachschlagen beim diktieren startet kein modell und lädt nichts — ist die suche nicht bereit, gilt ein einfacher textabgleich.",
          },
        ],
      },
      local: {
        title: "lokale modelle",
        blocks: [
          {
            h: "lokale spracherkennung: drei wege",
            p: "alles auf dieser seite gilt nur, wenn im modelle-tab lokal · sicher gewählt ist. bei online läuft alles über OpenAI, und nichts läuft stattdessen lokal. in der karte „lokale spracherkennung“ (nur unter lokal · sicher sichtbar) wählst du, womit rede lokal transkribiert: Whisper (wie bisher, der standard), Apple Speech oder Moonshine · Deutsch. lokal · sicher ist verfügbar, sobald die gewählte engine bereit ist — ein Whisper-modell muss dafür nicht installiert sein. die wahl zu speichern lädt nichts, ändert dein Whisper-modell nicht und schaltet keinen live-schalter um. rede wechselt beim start weder die engine noch lädt es modelle; was du früher gewählt hast, bleibt — auch bei online gespeichert, aber ohne wirkung, bis du zu lokal · sicher wechselst.",
          },
          {
            h: "Whisper (standard)",
            p: "du lädst ein Whisper-modell (CoreML) von Hugging Face. danach läuft die lokale transkription komplett on-device — kein audio verlässt den mac. Whisper ist auch der einzige rückfall, wenn eine andere lokale engine ausfällt.",
          },
          {
            h: "Apple Speech",
            p: "braucht macOS 26 auf Apple Silicon. die deutschen sprachdaten lädt macOS selbst über Apples eigenen weg, wenn du „vorbereiten“ drückst — das kann einige minuten dauern, und rede kann sie nicht entfernen. ist die engine noch nicht „bereit“, nutzt rede stattdessen dein installiertes Whisper-modell.",
          },
          {
            h: "Moonshine · Deutsch",
            p: "Moonshine German Small (streaming, Moonshine Voice 0.1.5 in rede 1.2.0), MIT-lizenz, ab macOS 14, rund 122 MB. „laden“ holt die dateien von download.moonshine.ai; jede datei wird gegen eine fest hinterlegte SHA-256-prüfsumme geprüft. „prüfen“ kontrolliert installierte dateien ohne internet und lädt nichts, „entfernen“ legt sie in den papierkorb.",
          },
          {
            h: "live-text lokal",
            p: "ein eigener schalter, standardmäßig aus: die pille zeigt dann schon beim sprechen den text, erkannt auf deinem mac von Apple Speech oder Moonshine. er gilt nur im sicheren lokalmodus (bei online ist er nicht sichtbar, die gespeicherte stellung bleibt erhalten) und sendet nichts — der OpenAI-live-text unter online-extras ist das gegenstück für den online-weg und bleibt im sicheren lokalmodus gesperrt. beide engines liefern deutschen text, aber nicht fehlerfrei: namen und e-mail-adressen kommen manchmal falsch an, prüf wichtige angaben. wir behaupten nicht, dass eine engine genauer oder schneller als Whisper ist.",
          },
          {
            h: "wenn live nicht sauber endet",
            p: "endet live vollständig, übernimmt rede den text und spart die zweite transkription — „vollständig“ heißt nicht, dass jedes wort stimmt. ist das ergebnis unvollständig oder scheitert die engine, vertraut rede ihm nicht und transkribiert die aufnahme danach mit deinem installierten lokalen Whisper-modell. einen rückfall in die cloud gibt es nicht; ohne Whisper-modell auch keinen rückfall. abbrechen verwirft den lauf.",
          },
          {
            h: "umschreiben mit llama.cpp",
            p: "für lokales umschreiben und embeddings bringt rede einen llama.cpp-server mit, der nur auf 127.0.0.1 lauscht. das GGUF-modell wählst du ebenfalls im fenster „modelle“.",
          },
          {
            h: "modelle auswählen",
            p: "der katalog reicht von kleinen bis zu großen modellen: neu sind Gemma 4 12B und Qwen3.8 27B (jeweils Q4_0); kleinere Qwen3.5- und Gemma-4-einträge (E2B, E4B) sowie ältere Qwen3- und Gemma-3-modelle bleiben verfügbar. rede zeigt dir anhand von chip, arbeitsspeicher und freiem speicher, ob ein modell bequem, knapp oder gar nicht passt — und sperrt „laden“, wenn der speicherplatz fehlt. neue einträge tragen „neu“ und „nicht lokal geprüft“; „lädt und läuft“ heißt nur, dass genau diese datei geladen und gelaufen ist, kein qualitätsurteil. eine GGUF-datei wird erst geladen, wenn du „laden“ drückst. größenangaben sind schätzungen, kein tempo-versprechen.",
          },
          {
            h: "warum keine modell-empfehlung",
            p: "rede empfiehlt derzeit kein lokales modell. dass ein modell in den arbeitsspeicher passt oder lädt, sagt nichts über die qualität des umschreibens. in unseren kleinen deutschen umschreib-tests haben die getesteten kandidaten nicht verlässlich jede vorgegebene tatsache erhalten; deshalb ist keiner hervorgehoben. wo rede eine exakte datei selbst geprüft hat, zeigt das fenster nur eine neutrale zahl daneben — kein qualitätsmaß und keine rangliste. die übrigen neuen einträge sind gar nicht auf umschreib-qualität getestet. probier ein modell an deinem eigenen text, bevor du dich darauf verlässt. hast du schon eine Gemma-4-E4B-Q4_K_M-datei im einsatz, bleibt sie gültig; der herausgeber hat diese quantisierung zurückgezogen, deshalb bieten wir sie nicht neu an.",
          },
          {
            h: "kontext-fenster",
            p: "wie viel text ein lokales modell auf einmal sieht, bestimmt der laufende server, nicht die modellkarte — „128K“ dort ist nicht das, was rede bereitstellt. lokale modelle laufen mit konservativen 4.096 tokens, auch die Qwen3.5-einträge. nur für eine exakte datei, die erwähnte Gemma-4-E4B-Q4_K_M, gibt es eine messung für ein größeres fenster (16.384 tokens auf dem 48-GB-Apple-Silicon-testrechner); auf kleineren macs schätzt rede ein kleineres. kontext aus anderen apps wird darauf zugeschnitten, ein langer text wird lokal also stärker gekürzt als online.",
          },
          {
            h: "alles an einem ort",
            p: "das fenster „modelle“ verwaltet Whisper-modelle und umschreib-modelle gemeinsam: laden, neu prüfen, löschen — jede zeile ist gleich aufgebaut. löschen entfernt Whisper- und GGUF-dateien sofort und endgültig; nur Moonshine-dateien gehen in den papierkorb. das embedding-modell für das semantische schreibgedächtnis verwaltest du im fenster „gedächtnis & privatsphäre“. Apple Speech und Moonshine verwaltest du in der karte „lokale spracherkennung“. rede läuft auf Apple Silicon und Intel; die optionale Metal-beschleunigung für lokale modelle gibt es nur auf Apple Silicon, zum tempo auf Intel machen wir keine aussage.",
          },
        ],
      },
    },
  },
  legal: {
    privacy: {
      title: "datenschutz",
      updated: "stand: 19. oktober 2026",
      intro:
        "rede ist eine lokale macOS-app ohne hosted backend. diese erklärung beschreibt, welche daten die app verarbeitet und wohin sie — wenn überhaupt — gehen.",
      sections: [
        {
          h: "keine erhebung durch uns",
          p: "wir betreiben keinen server für rede. die app sendet keine telemetrie, keine nutzungsdaten und keine absturzberichte an uns. es gibt kein konto und keine registrierung.",
        },
        {
          h: "lokale verarbeitung",
          p: "im sicheren lokalmodus gehen dein diktat-audio und -text nicht an OpenAI: die transkription läuft on-device mit Whisper, Apple Speech oder Moonshine — je nach deiner wahl —, umschreiben und embeddings über ein gebündeltes llama.cpp, das nur lokal (127.0.0.1) erreichbar ist. live-text lokal läuft nur dort auf deinem mac und sendet nichts; OpenAI-live-text und automatik sind ausgeschaltet und öffnen keine verbindung. online und lokal schließen sich aus: rede wechselt bei einem fehler nicht auf die andere seite. der zusätzliche diktier-hotkey (früher „Diktat lokal“) folgt derselben wahl wie jedes diktat; einen nur-lokal-hotkey gibt es nicht. temporäre audiodateien löscht rede nach der verarbeitung oder beim abbrechen; das wird bei jedem lauf versucht, eine absolute garantie ist es nicht.",
        },
        {
          h: "online-modi (OpenAI)",
          p: "wenn du den online-weg nutzt, laufen spracherkennung, live-text und umschreiben ausschließlich über OpenAI: audio bzw. text werden direkt an OpenAI übermittelt und dort gemäß den bedingungen von OpenAI verarbeitet. die übertragung erfolgt mit deinem eigenen api-key. wir sind an dieser übertragung technisch nicht beteiligt. wie lange OpenAI anfragen aufbewahrt, steuert rede nicht — bitte beachte die datenschutzhinweise von OpenAI und die einstellungen deines OpenAI-kontos.",
        },
        {
          h: "optionale online-extras",
          p: "OpenAI-live-text und automatik sind standardmäßig aus und im sicheren lokalmodus gesperrt. OpenAI-live-text überträgt mikrofon-audio schon, während du sprichst (zusammen mit der gewählten sprache und stichwörtern). abbrechen stoppt das weitere senden; bereits gesendetes audio lässt sich nicht zurückholen. klappt live-text nicht, kann die aufnahme danach wie gewohnt zur transkription an OpenAI gesendet werden. live-text lokal ist ein eigener schalter, der nur im sicheren lokalmodus gilt: er erkennt auf deinem mac und sendet nichts. automatik sendet zur zweckerkennung einen begrenzten ausschnitt: bis zu 2.000 zeichen diktat, 800 zeichen markierten text, 800 zeichen aus dem aktuellen feld (eigener schalter) und den app-namen (80 zeichen), insgesamt höchstens 4.000 zeichen. nicht gesendet werden screenshots, fenstertitel, dateiinhalte, inhalte aus passwortfeldern, der größere umschreib-kontext und mail-verläufe. bei unsicherem ergebnis, zeitüberschreitung (2,5 sekunden) oder fehler läuft der normale ablauf unverändert weiter.",
        },
        {
          h: "schlüssel & einstellungen",
          p: "dein OpenAI-key wird ausschließlich in der macOS-keychain gespeichert. einstellungen und optionaler verlauf, vokabular und memory liegen lokal in deinem benutzerverzeichnis; wir rufen sie nicht ab. lokal gespeichert heißt aber nicht „nie gesendet“: nutzt ein modus beim online-umschreiben memory, vokabular, kontext oder — falls du sie speicherst — Mail-verläufe, gehen die dafür ausgewählten ausschnitte als teil der anfrage an OpenAI. im sicheren lokalmodus bleiben sie auf deinem mac. die liste erzeugter formulierungen behält höchstens 30 tage und 300 einträge.",
        },
        {
          h: "kontext aus anderen apps",
          p: "darf ein modus kontext nutzen, liest rede das aktuelle feld, deine markierung und — wo die app es über die bedienungshilfen hergibt — das nächstgelegene dokument oder den artikel (erfassung bis 128.000 zeichen; beim online-umschreiben höchstens 96.000 zeichen davon, lokal nur so viel, wie das lokale modell verarbeitet). rede macht keine screenshots, liest keine seitenleisten, feeds, navigation oder passwortfelder und ändert nichts an der anderen app. nicht klassifizierbares bleibt ungelesen; gibt eine app nichts her, bleibt es bei feld und markierung. roher text aus beliebigen dokumenten wird nicht dauerhaft gespeichert.",
        },
        {
          h: "Apple Mail und gespeicherte Mail-verläufe",
          p: "beides ist optional, standardmäßig aus und voneinander unabhängig. die Apple-Mail-anbindung liest nur beim start eines diktats, nur lesend und nur im vordersten Mail-fenster: ausgewählte und damit verknüpfte sichtbare nachrichten (höchstens 200 nachrichten, 200.000 zeichen je nachricht, 2 mio. zeichen, 3 sekunden), nie anhänge, quelltext oder den text eines entwurfs. dafür fragt macOS einmal nach der automation-berechtigung für Mail. der kontext geht beim online-umschreiben mit an OpenAI, wenn dein modus ihn nutzt. nur wenn du das speichern von Mail-verläufen eigens einschaltest, behält rede die roh-texte geöffneter verläufe als private dateien (nur für dich lesbar) in deinem benutzerverzeichnis — ohne ablauf, bis du sie in den papierkorb legst; bei 2 GB oder 20.000 verläufen pausiert das speichern. entwürfe werden nie gespeichert. du kannst verläufe einzeln in den papierkorb legen, zurückholen oder alle nach bestätigung entfernen, auch bei ausgeschaltetem speichern.",
        },
        {
          h: "updates und modell-downloads",
          p: "rede prüft einmal täglich und auf wunsch bei GitHub auf updates. die https-anfrage an den release-feed nennt app und version — kein systemprofil, keine kennungen, keine inhalte. standardmäßig lädt Sparkle ein gefundenes update (das signierte archiv aus den GitHub-releases) im hintergrund und installiert es beim beenden der app, ohne ein laufendes diktat zu unterbrechen. archive werden vor dem entpacken gegen einen fest hinterlegten EdDSA-schlüssel geprüft. beides schaltest du im tab app unter updates ein oder aus; bereits getroffene entscheidungen bleiben erhalten. modelle und die katalogliste lädt die app auf wunsch direkt von Hugging Face; die Moonshine-dateien kommen auf „laden“ von download.moonshine.ai (jede datei wird gegen eine hinterlegte prüfsumme geprüft), und die deutschen sprachdaten für Apple Speech installiert macOS auf „vorbereiten“ über Apple. diese zugriffe gibt es auch im sicheren lokalmodus; wie bei jeder web-anfrage sehen GitHub, Hugging Face bzw. Moonshine dabei technisch notwendige verbindungsdaten wie die ip-adresse.",
        },
        {
          h: "diese website",
          p: "die website wird statisch ausgeliefert. der hosting-anbieter kann technisch notwendige server-logs (z. b. ip-adresse, zeitpunkt) verarbeiten. details dazu im impressum bzw. beim jeweiligen anbieter.",
        },
      ],
    },
    imprint: {
      title: "impressum",
      intro: "angaben gemäß § 5 DDG (digitale-dienste-gesetz).",
      sections: [
        {
          h: "anbieter",
          p: "[name / firma]\n[straße & hausnummer]\n[plz & ort]\n[land]",
        },
        { h: "kontakt", p: "e-mail: [deine-adresse@example.com]" },
        {
          h: "verantwortlich für den inhalt",
          p: "[name], anschrift wie oben.",
        },
        {
          h: "haftungsausschluss",
          p: "rede ist experimentelle open-source-software, bereitgestellt „wie besehen“ ohne gewähr. die nutzung erfolgt auf eigene verantwortung. für inhalte externer links wird keine haftung übernommen.",
        },
      ],
      placeholder:
        "platzhalter — bitte vor dem öffentlichen launch mit deinen echten angaben ersetzen.",
    },
  },
  meta: {
    title: "rede — einfach reden, der rest passiert",
    description:
      "rede ist eine native macOS-menüleisten-app fürs diktieren, transkribieren und umschreiben — lokal mit spracherkennung auf dem mac + llama.cpp oder online mit deinem eigenen OpenAI-key.",
  },
} as const;

const en = {
  nav: {
    features: "what it does",
    how: "how it works",
    privacy: "private",
    docs: "docs",
    download: "download",
  },
  hero: {
    eyebrow: "macos menu bar app",
    titleLead: "just talk.",
    titleAccent: "the rest just happens.",
    sub: "rede lives in your menu bar. hit a hotkey, talk, let go — and your text is there. cleaner, calmer, or just as you said it. your call.",
    ctaPrimary: "download rede",
    ctaSecondary: "view on github",
    smallprint:
      "for macOS. local speech recognition and local rewriting on your mac — or online with your own OpenAI key. no account, no hosted backend, no telemetry.",
    badgeLive: "listening",
  },
  modes: {
    heading: "one mode per job.",
    sub: "each mode has its own hotkey and its own model — from raw dictation to a fully drafted email. take only what you need.",
    items: [
      {
        key: "diktat",
        accent: "var(--color-mode-diktat)",
        name: "Dictate",
        tagline: "voice in. text out.",
        desc: "transcription via the path you chose: online through OpenAI, on your mac under local · secure. long thoughts land straight as clean text — and if you like, you can read along in the pill while you speak.",
      },
      {
        key: "lokal",
        accent: "var(--color-mode-lokal)",
        name: "Extra dictate",
        tagline: "another hotkey. same path.",
        desc: "an additional dictation hotkey (fn + Shift + Ctrl), formerly called “Dictate local”. it works like Dictate and follows your global choice: online through OpenAI, on your mac with your chosen local engine under local · secure. there is no local-only hotkey — if nothing should go to OpenAI, set processing to local · secure. existing modes, hotkeys and names stay as they are.",
      },
      {
        key: "email",
        accent: "var(--color-mode-text)",
        name: "Email",
        tagline: "dictated, fully drafted.",
        desc: "say roughly what it should cover — rede turns it into a clearly structured email, reads formal/informal and can use context from the field you're in. in Apple Mail, optionally the thread you have open.",
      },
      {
        key: "prompt",
        accent: "var(--color-mode-dampf)",
        name: "Prompt",
        tagline: "spoken, cleanly prompted.",
        desc: "dictate your task — rede shapes it into a precise prompt for AI coding agents like Claude Code or Codex. it's told not to make anything up.",
      },
      {
        key: "social",
        accent: "var(--color-mode-emoji)",
        name: "Social",
        tagline: "text in. emoji on top.",
        desc: "your spoken text becomes a social post with fitting emoji — density adjustable from light to heavy.",
      },
    ],
  },
  how: {
    heading: "how it works",
    sub: "three steps, then it's muscle memory.",
    steps: [
      {
        n: "01",
        title: "press the hotkey",
        desc: "in any app — the global shortcut fires rede instantly. hold or toggle, whatever suits you.",
      },
      {
        n: "02",
        title: "just talk",
        desc: "the floating pill shows you it's listening. with live text (optional — from OpenAI online, on your mac under local · secure) you can read along as you speak. let go when you're done.",
      },
      {
        n: "03",
        title: "text is there",
        desc: "rede types the text straight into the active field; for safety it also stays on your clipboard. in the rewrite modes, automatik (optional) can first work out whether your dictation is an email or an AI prompt.",
      },
    ],
  },
  privacy: {
    heading: "honest about what goes where",
    sub: "privacy isn't a marketing feature. here's the plain truth:",
    columns: [
      {
        key: "local",
        tone: "lime",
        label: "local",
        title: "stays on your mac",
        points: [
          "under local · secure, local transcription (Whisper, Apple Speech or Moonshine) and local rewriting + embeddings (bundled llama.cpp on 127.0.0.1) run fully on your mac",
          "in secure local mode, dictation audio and text don't go to OpenAI. live text runs locally there — OpenAI live text and automatik are off and open no connection",
          "online and local are mutually exclusive: when something fails, rede never quietly falls back from local to OpenAI. saved settings for the other side are kept and only take effect after you switch",
          "in secure local mode, only the local model uses context, memory and stored mail threads",
          "rede only stores mail threads if you switch that on separately: private files on your mac, no expiry, until you move them to the trash",
          "no hosted rede backend, no account, no telemetry",
          "rede clears temporary audio files after processing or on cancel — it attempts this on every run",
          "update checks (GitHub) and model downloads (Hugging Face, Moonshine, Apple) remain possible, but carry no content",
        ],
      },
      {
        key: "online",
        tone: "violet",
        label: "online",
        title: "goes straight to OpenAI",
        points: [
          "when online is selected, rede sends audio and text directly to OpenAI — for transcription, live text and rewriting, with your own key. nothing then runs on a local engine instead",
          "the key lives only in the macOS keychain; there's no proxy and no caching on our side",
          "memory, vocabulary, context from the app and — if you switch it on — stored mail threads live locally. if a mode uses them while rewriting online, the matching parts go along in the request (the context is capped at 96,000 characters)",
          "OpenAI live text (optional, off by default) sends audio while you speak. cancelling stops further sending — audio already sent can't be recalled",
          "automatik (optional, off by default) sends a bounded excerpt to work out the purpose — never from password fields",
          "how long OpenAI keeps requests isn't something rede controls",
          "for sensitive work: use local mode or review what you send first",
        ],
      },
    ],
  },
  shots: {
    heading: "a look inside",
    sub: "real screenshots from an earlier version — the interface has moved on since. the local speech card and the memory and mail switches aren't in them yet.",
    items: [
      {
        src: "/screenshots/menubar.png",
        caption: "the menu bar pill in action",
      },
      {
        src: "/screenshots/modes.png",
        caption: "configure modes — name, shortcut, model",
      },
      {
        src: "/screenshots/local-models.png",
        caption: "manage models in one place",
      },
    ],
  },
  download: {
    heading: "let's talk.",
    sub: "download rede, give it the hotkey of your choice, and start speaking.",
    requirement:
      "for macOS 14+ · .zip · signed locally, not notarized · updates via Sparkle",
    cta: "download rede",
    secondary: "source on github",
    development: "what’s new in the source",
    note: "version 1.2.0 (build 7) for macOS. open source under the MIT license. if macOS asks on first launch, choose “open anyway” under privacy & security. experimental — review it yourself before sensitive use.",
  },
  footer: {
    tagline: "voice-first. local-first. honest.",
    builtWith: "a native macOS menu bar app.",
    cols: {
      product: "product",
      resources: "resources",
      legal: "legal",
    },
    links: {
      features: "what it does",
      download: "download",
      docs: "docs",
      github: "github",
      changelog: "changelog",
      privacy: "privacy",
      imprint: "imprint",
    },
    rights: "no account. no backend. just your mac and your voice.",
  },
  docs: {
    title: "docs",
    sub: "short and concrete. everything you need for the first setup.",
    tocLabel: "topics",
    nav: {
      index: "overview",
      setup: "setup",
      hotkeys: "hotkeys",
      openai: "OpenAI, context & memory",
      local: "local models",
    },
    backToDocs: "back to docs",
    pages: {
      index: {
        title: "getting started with rede",
        intro:
          "rede is a menu bar app for macOS with a german interface. no account needed — just the app, the required permissions, and either an OpenAI key or local models. start with setup. in version 1.2.0 you can dictate locally, use context from the active app and connect Apple Mail if you choose.",
        cards: [
          {
            to: "setup",
            title: "setup",
            desc: "installation, permissions, first run and changes in the source.",
          },
          {
            to: "hotkeys",
            title: "hotkeys",
            desc: "per-mode global shortcuts, hold vs. toggle.",
          },
          {
            to: "openai",
            title: "OpenAI, context & memory",
            desc: "your own key, live text, automatik — and how context, memory and the Apple Mail connector work.",
          },
          {
            to: "local",
            title: "local models",
            desc: "use Whisper, Apple Speech, Moonshine and llama.cpp under local · secure — your dictation stays on the mac.",
          },
        ],
      },
      setup: {
        development: {
          title: "what’s new in the source",
          intro: "these changes are on the main branch on GitHub. the published download is rede 1.2.0 (build 7).",
          blocks: [
            {
              h: "transcribe audio files in Shortcuts",
              p: "in macOS Shortcuts, search for rede’s “Audiodatei transkribieren” action. pass it an audio file from the previous action. rede returns text to the next action and leaves the original file intact. in local · secure mode, rede processes the file on your Mac. in online · OpenAI mode, rede sends a copy of the audio to OpenAI for transcription.",
            },
            {
              h: "less waiting when online live text stalls",
              p: "if OpenAI hasn’t confirmed the live connection when you release the hotkey, rede waits up to a quarter second for it and then uses the saved recording for online transcription.",
            },
            {
              h: "prepare Whisper for offline dictation",
              p: "when you install or repair a supported Whisper model, rede also saves the text files it needs on your Mac. rede shows a notice if those files are missing from an older installation. repairing it requires a one-time internet connection.",
            },
            {
              h: "clearing writing memory cancels pending analysis",
              p: "when you clear writing memory, an analysis that was already running cannot put the deleted entries back.",
            },
          ],
        },
        title: "setup",
        blocks: [
          {
            h: "1 · install",
            p: "download the latest .zip from the github releases page, unpack it and drag rede into your applications folder. on first start it appears as a menu bar icon — no dock window. the app is signed with a local certificate but not notarized by Apple: if macOS asks on first launch, open system settings → privacy & security and choose “open anyway”. that is not Developer ID trust.",
          },
          {
            h: "2 · grant permissions",
            p: "rede needs the microphone (to record) and accessibility (for global hotkeys, pasting into other apps and reading context). the onboarding wizard walks you through it. only if you switch on the optional Apple Mail connector does macOS additionally ask for automation permission for Mail — and only then.",
          },
          {
            h: "3 · choose processing",
            p: "pick one path in the models tab: online or local · secure. the two are mutually exclusive. online: speech recognition, live text and rewriting all run through OpenAI. local · secure: everything runs on your mac (local speech recognition + llama.cpp) and nothing goes to OpenAI. the choice applies to all rewrite modes, custom ones included. the additional dictation hotkey (fn + Shift + Ctrl, formerly “Dictate local”) follows this choice like any other dictation — there is no local-only hotkey. which local speech recognition runs — Whisper (default), Apple Speech or Moonshine — you choose under local · secure in the “lokale spracherkennung” card; choosing alone downloads nothing. saved settings for the other side are kept and only take effect after you switch.",
          },
          {
            h: "4 · first test",
            p: "the wizard has a safe test step: speak briefly without anything being auto-pasted. if the text shows up, you're set.",
          },
          {
            h: "5 · updates",
            p: "once a day rede checks GitHub for new versions and, by default, downloads them in the background so they install when you quit — that never interrupts a running dictation. both are switches in the app tab under updates, and anything you've already set there stays. all that leaves your mac is a normal https request with the app and its version, no content.",
          },
        ],
      },
      hotkeys: {
        title: "hotkeys",
        blocks: [
          {
            h: "one shortcut per mode",
            p: "each of the five modes has its own global hotkey. set it in the modes tab via the recorder: tap the field, press the combo, apply.",
          },
          {
            h: "hold or toggle",
            p: "hold = recording runs while you press the key. toggle = press once to start, again to stop. you make this choice globally in the modes tab, in the “aufnahme & tastenkürzel” card, or in onboarding.",
          },
          {
            h: "cancel",
            p: "esc — or the ✕ in the pill — cancels a running dictation: nothing is pasted and the result is discarded. whatever has already been sent to OpenAI can't be recalled; with OpenAI live text, that includes the audio you spoke up to that point. local live text sends nothing.",
          },
        ],
      },
      openai: {
        title: "OpenAI, context & memory",
        blocks: [
          {
            h: "why your own key",
            p: "rede has no hosted backend. when online is selected, speech recognition, live text and rewriting talk to OpenAI directly — billed via your own key. a ChatGPT subscription isn't enough; you need a platform key.",
          },
          {
            h: "where to get it",
            p: "log in at platform.openai.com, create a new key under “API keys” and copy it. paste it into the key field of the “modelle” window (open it with “modelle öffnen” in the models tab; the field appears when online is selected) — it only ever lands in the macOS keychain.",
          },
          {
            h: "cost",
            p: "you pay usage-based directly to OpenAI — for transcribing, for rewriting and for the optional online extras. exact prices are on the OpenAI pricing page.",
          },
          {
            h: "model & thinking effort",
            p: "new rewrite modes start on GPT-6 Luna, the recommended default. you can pick a different OpenAI model per mode. GPT-6.1 Sol is the other curated choice, optional per mode: with Sol, rede sends no thinking effort until you choose one (OpenAI's default applies meanwhile); models you already saved stay as they are. for Luna there's also a thinking effort: off is the default, while medium, high and very high let the model think longer — so your text arrives later. rede never switches your existing modes on its own; the “modelle” window only shows an offer, and you can turn it down.",
          },
          {
            h: "live text while you speak (OpenAI)",
            p: "in the “modelle” window, under online extras, you can switch on live text (off by default). your audio then goes to OpenAI while you speak, and the pill shows the text as it comes: settled words in solid, still-changing ones quieter. the text is inserted at the end, as always. if live text doesn't work out, rede transcribes the recording afterwards as usual through OpenAI — never on a local engine. cancelling stops further sending — audio already sent can't be recalled. the online extras exist only when online is selected; in secure local mode this OpenAI live text is off. local live text — recognized on your mac, without OpenAI — is its own switch and applies only in secure local mode (see “local models”).",
          },
          {
            h: "automatik: working out the purpose",
            p: "automatik (also off by default) works out what your dictation is for — an email, an instruction for an AI, or something else — and adapts the rewrite: clearly paragraphed text for an email, a precise instruction for an AI prompt. your mode's tone and emoji settings stay as they are, and which mode runs never changes. to switch it on (online only): first in the “modelle” window under online extras, then per mode with the “zweck automatisch erkennen” switch. it only exists in modes with a rewrite step, never in plain dictation. a short line under the result says what happened.",
          },
          {
            h: "automatik: what gets sent",
            p: "for the detection, a bounded excerpt goes to OpenAI: up to 2,000 characters of dictation, 800 characters of selected text, 800 characters from the current field (its own switch) and the app name, at most 4,000 characters in total. never screenshots, window titles, files or password fields. the larger rewrite context and opened mail threads are never part of it. if the detection is unsure, the dictation is too short, or OpenAI hasn't answered after 2.5 seconds, everything runs as it would without automatik. it's a helper, not a guarantee.",
          },
          {
            h: "context in all apps",
            p: "when rewriting, rede uses what you allow: the current field and your selection — and, where the app exposes it through accessibility, the nearest document or article around your cursor. up to 128,000 characters are read; rede picks the most relevant parts: online at most 96,000 characters, locally only as much as the local model really handles. never a screenshot of your desktop, no sidebars, feeds, navigation or password fields; rede changes nothing in the other app. if an app exposes nothing, it honestly stays with the field and selection. this applies to all apps, not just Apple Mail — but without a promise of full context everywhere: for Word, Pages and Electron apps the logic is so far only checked against test data, not against the real apps. you switch on field reading per mode; the overview in the “gedächtnis & privatsphäre” window states, for your active path, where that text goes: online with the request to OpenAI, under local · secure only on your mac.",
          },
          {
            h: "memory in all apps",
            p: "memory is opt-in and lives locally. your vocabulary helps in every app, not just in mail. on top come relevant earlier phrasings that rede itself generated, drawn from across all your ordinary destinations (mail, chat, document), not only the same kind of text; prompt and code targets never get facts from mails. that list of generated phrasings keeps at most 30 days and 300 entries. raw text from arbitrary documents or web pages isn't stored permanently. if an online mode uses memory, the matching terms and excerpts go along in the request to OpenAI; in secure local mode they stay on the mac.",
          },
          {
            h: "Apple Mail: a deeper connector (optional)",
            p: "on top of the general context there is a dedicated Apple Mail connector. it's off by default: only when you switch it on (Mail has to be running) does macOS ask for automation permission — the only moment rede asks. after that rede reads only when a dictation starts, only in the front Mail window and read-only: the selected messages and the visible messages linked to them by message-id, references and in-reply-to — headers first, then only the text of linked messages. no background watching, no crawling the mailbox, no attachments, no source, never the text of your draft. if you deny access, rede falls back to the field and says so.",
          },
          {
            h: "Apple Mail: limits",
            p: "for a reply, rede matches subject, participants and quote — that stays a guess, not proof. at most 200 messages, 200,000 characters per message, 2 million characters in total and 3 seconds; the rewrite receives a smaller pack chosen by relevance. a closed set of references doesn't mean the thread is complete or the latest — rede can't see replies you haven't opened. the automatik detection keeps its small excerpt; a mail thread never goes there.",
          },
          {
            h: "store mail threads locally (optional)",
            p: "a second, separate switch, also off. only when it's on does rede keep the raw text of the mail threads you had open, as private files in your user directory. they don't expire; they only go away when you move them to the trash. at 2 GB or 20,000 threads storing pauses, and what's there stays. in the “gedächtnis & privatsphäre” window (gedächtnis facet) you move single threads to the trash and restore them, or remove all after confirming — even while storing is off, and that doesn't turn storing back on. rede never stores drafts or attachments. the list of generated phrasings (30 days, 300 entries) stays separate. stored locally doesn't mean “never sent”: if an online mode uses the thread, the matching context goes to OpenAI too; in secure local mode it stays on the mac. looking it up while you dictate starts no model and downloads nothing — if the search isn't ready, a simple text match applies.",
          },
        ],
      },
      local: {
        title: "local models",
        blocks: [
          {
            h: "local speech recognition: three ways",
            p: "everything on this page applies only when local · secure is selected in the models tab. with online, everything goes through OpenAI and nothing runs locally instead. in the “lokale spracherkennung” card in the “modelle” window (visible only under local · secure) you choose what rede transcribes with locally: Whisper (as before, the default), Apple Speech or Moonshine · Deutsch. local · secure is available as soon as the engine you chose is ready — a Whisper model doesn't have to be installed for that. saving the choice downloads nothing, doesn't change your Whisper model and flips no live switch. at launch rede neither switches the engine nor downloads models; whatever you chose earlier stays — while online is selected it is stored but has no effect until you switch to local · secure.",
          },
          {
            h: "Whisper (default)",
            p: "you download a Whisper model (CoreML) from Hugging Face. after that local transcription runs fully on-device — no audio leaves the mac. Whisper is also the only fallback when another local engine fails.",
          },
          {
            h: "Apple Speech",
            p: "needs macOS 26 on Apple silicon. macOS itself downloads the german speech data through Apple's own channel when you press “vorbereiten” — that can take a few minutes, and rede can't remove it. if the engine isn't “bereit” yet, rede uses your installed Whisper model instead.",
          },
          {
            h: "Moonshine · Deutsch",
            p: "Moonshine German Small (streaming, Moonshine Voice 0.1.5 in rede 1.2.0), MIT license, from macOS 14, about 122 MB. “laden” fetches the files from download.moonshine.ai; every file is checked against a pinned SHA-256 checksum. “prüfen” checks installed files without internet and downloads nothing; “entfernen” moves them to the trash.",
          },
          {
            h: "local live text",
            p: "its own switch, off by default: the pill then shows the text while you speak, recognized on your mac by Apple Speech or Moonshine. it applies only in secure local mode (with online it isn't shown, and its saved position is kept) and sends nothing — the OpenAI live text under online extras is the counterpart for the online path and stays blocked in secure local mode. both engines produce german text, but not flawlessly: names and email addresses sometimes come out wrong, so check important details. we don't claim that either engine is more accurate or faster than Whisper.",
          },
          {
            h: "when live doesn't end cleanly",
            p: "if live ends completely, rede takes the text and saves the second transcription — “completely” doesn't mean every word is right. if the result is incomplete or the engine fails, rede doesn't trust it and transcribes the recording afterwards with your installed local Whisper model. there is no cloud fallback; without a Whisper model there is no fallback at all. cancelling discards the run.",
          },
          {
            h: "rewriting with llama.cpp",
            p: "for local rewriting and embeddings rede bundles a llama.cpp server that only listens on 127.0.0.1. you pick the GGUF model in the “modelle” window too.",
          },
          {
            h: "choosing a model",
            p: "the catalog runs from small to large models: new are Gemma 4 12B and Qwen3.8 27B (both Q4_0), while smaller Qwen3.5 and Gemma 4 (E2B, E4B) entries and older Qwen3 and Gemma 3 models remain available. based on your chip, memory and free disk, rede shows whether a model fits comfortably, tightly or not at all — and disables “laden” when disk space is short. new entries carry “neu” and “nicht lokal geprüft”; “lädt und läuft” only means that exact file loaded and ran, not a quality verdict. a GGUF file downloads only when you press “laden”. sizes are estimates, not a speed promise.",
          },
          {
            h: "why no model recommendation",
            p: "rede currently recommends no local model. a model fitting in memory or loading says nothing about how well it rewrites. in our small german rewrite tests the candidates we tried didn't reliably keep every given fact, so none is highlighted. where rede has checked an exact file itself, the window shows that check as a neutral count next to the file — not a quality measure or a ranking. the other new entries haven't been tested for rewrite quality at all. try a model on your own text before relying on it. if you already use a Gemma 4 E4B Q4_K_M file, it stays valid; the publisher withdrew that quantization, so we don't offer it anew.",
          },
          {
            h: "context window",
            p: "how much text a local model sees at once is set by the running server, not by the model card — “128K” there isn't what rede provides. local models run with a conservative 4,096 tokens, the Qwen3.5 entries included. only for one exact file, the Gemma 4 E4B Q4_K_M mentioned above, is there a measurement for a larger window (16,384 tokens on the 48 GB Apple silicon test mac); on smaller macs rede estimates a smaller one. context from other apps is trimmed to that, so a long text is cut harder locally than online.",
          },
          {
            h: "all in one place",
            p: "the “modelle” window manages Whisper models and rewrite models together: load, re-check, delete — every row is built the same way. deleting removes Whisper and GGUF files at once and for good; only Moonshine files go to the trash. the embedding model for semantic writing memory is managed in the “gedächtnis & privatsphäre” window. you manage Apple Speech and Moonshine in the “lokale spracherkennung” card. rede runs on Apple silicon and Intel; the optional Metal acceleration for local models is Apple silicon only, and we make no statement about speed on Intel.",
          },
        ],
      },
    },
  },
  legal: {
    privacy: {
      title: "privacy",
      updated: "last updated: october 19, 2026",
      intro:
        "rede is a local macOS app with no hosted backend. this notice describes what data the app processes and where it goes — if anywhere.",
      sections: [
        {
          h: "no collection by us",
          p: "we run no server for rede. the app sends no telemetry, usage data or crash reports to us. there is no account and no registration.",
        },
        {
          h: "local processing",
          p: "in secure local mode, your dictation audio and text don't go to OpenAI: transcription runs on-device with Whisper, Apple Speech or Moonshine — your choice —, rewriting and embeddings via a bundled llama.cpp reachable only locally (127.0.0.1). local live text runs on your mac only there and sends nothing; OpenAI live text and automatik are switched off and open no connection. online and local are mutually exclusive: when something fails, rede does not switch to the other side. the additional dictation hotkey (formerly “Dictate local”) follows the same choice as any other dictation; there is no local-only hotkey. rede deletes temporary audio files after processing or on cancel; this is attempted on every run, but it is not an absolute guarantee.",
        },
        {
          h: "online modes (OpenAI)",
          p: "when you use the online path, speech recognition, live text and rewriting run exclusively through OpenAI: audio or text is sent directly to OpenAI and processed there under OpenAI's terms. the transfer uses your own api key. we are not technically involved in this transfer. how long OpenAI retains requests isn't something rede controls — please review OpenAI's privacy information and the settings of your OpenAI account.",
        },
        {
          h: "optional online extras",
          p: "OpenAI live text and automatik are off by default and blocked in secure local mode. OpenAI live text transmits microphone audio while you speak (together with the chosen language and keywords). cancelling stops further sending; audio already sent can't be recalled. if live text doesn't work out, the recording may be sent to OpenAI afterwards for transcription as usual. local live text is its own switch that applies only in secure local mode: it recognizes on your mac and sends nothing. to work out the purpose, automatik sends a bounded excerpt: up to 2,000 characters of dictation, 800 characters of selected text, 800 characters from the current field (its own switch) and the app name (80 characters), at most 4,000 characters in total. screenshots, window titles, file contents, content from password fields, the larger rewrite context and mail threads are not sent. on an unsure result, a timeout (2.5 seconds) or an error, the normal flow continues unchanged.",
        },
        {
          h: "key & settings",
          p: "your OpenAI key is stored solely in the macOS keychain. settings and optional history, vocabulary and memory live locally in your user directory; we don't retrieve them. stored locally doesn't mean never sent, though: if a mode uses memory, vocabulary, context or — if you store them — mail threads while rewriting online, the excerpts chosen for that go along as part of the request to OpenAI. in secure local mode they stay on your mac. the list of generated phrasings keeps at most 30 days and 300 entries.",
        },
        {
          h: "context from other apps",
          p: "when a mode may use context, rede reads the current field, your selection and — where the app exposes it through accessibility — the nearest document or article (capture up to 128,000 characters; for online rewriting at most 96,000 characters of that, locally only as much as the local model handles). rede takes no screenshots, reads no sidebars, feeds, navigation or password fields, and changes nothing in the other app. anything it can't classify stays unread; if an app exposes nothing, it stays with the field and selection. raw text from arbitrary documents isn't stored permanently.",
        },
        {
          h: "Apple Mail and stored mail threads",
          p: "both are optional, off by default and independent of each other. the Apple Mail connector reads only when a dictation starts, only read-only and only in the front Mail window: selected and linked visible messages (at most 200 messages, 200,000 characters per message, 2 million characters, 3 seconds), never attachments, source or the text of a draft. macOS asks once for automation permission for Mail. while rewriting online, that context goes along to OpenAI if your mode uses it. only if you separately switch on storing mail threads does rede keep the raw text of opened threads as private files (readable only by you) in your user directory — no expiry until you move them to the trash; at 2 GB or 20,000 threads storing pauses. drafts are never stored. you can move threads to the trash one by one, restore them, or remove all after confirming, even while storing is off.",
        },
        {
          h: "updates and model downloads",
          p: "once a day, and on request, rede checks GitHub for updates. the https request to the release feed names the app and its version — no system profile, no identifiers, no content. by default Sparkle downloads a found update (the signed archive from the GitHub releases) in the background and installs it when the app quits, without interrupting a running dictation. archives are checked against a pinned EdDSA key before extraction. you can switch both off in the app tab, under updates; choices you've already made are kept. models and the catalog list are fetched directly from Hugging Face when you ask for them; the Moonshine files come from download.moonshine.ai when you press “laden” (every file is checked against a stored checksum), and macOS installs the german speech data for Apple Speech from Apple when you press “vorbereiten”. these requests also happen in secure local mode; as with any web request, GitHub, Hugging Face and Moonshine technically see connection data such as your ip address.",
        },
        {
          h: "this website",
          p: "the website is served statically. the hosting provider may process technically necessary server logs (e.g. ip address, timestamp). see the imprint or the respective provider for details.",
        },
      ],
    },
    imprint: {
      title: "imprint",
      intro: "information pursuant to § 5 DDG (german digital services act).",
      sections: [
        {
          h: "provider",
          p: "[name / company]\n[street & number]\n[zip & city]\n[country]",
        },
        { h: "contact", p: "email: [your-address@example.com]" },
        {
          h: "responsible for content",
          p: "[name], address as above.",
        },
        {
          h: "disclaimer",
          p: "rede is experimental open-source software, provided “as is” without warranty. use is at your own risk. no liability is assumed for the content of external links.",
        },
      ],
      placeholder:
        "placeholder — please replace with your real details before going public.",
    },
  },
  meta: {
    title: "rede — just talk, the rest just happens",
    description:
      "rede is a native macOS menu bar app for dictation, transcription and rewriting — local with on-device speech recognition + llama.cpp or online with your own OpenAI key.",
  },
} as const;

export type Dictionary = typeof de;

const dictionaries: Record<Locale, Dictionary> = {
  de,
  // structural mirror of `de`; cast keeps literal types aligned
  en: en as unknown as Dictionary,
};

export function getDictionary(locale: Locale): Dictionary {
  return dictionaries[locale];
}
