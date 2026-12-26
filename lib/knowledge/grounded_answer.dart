import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;

import '../llm/local_llm.dart';
import 'app_help.dart';
import 'cold_person.dart';
import 'hybrid_retriever.dart';
import 'knowledge_package.dart';
import 'retriever.dart';
import 'language.dart';
import 'not_responding.dart';
import 'subjects.dart';
import 'water_question.dart';
import 'water_total.dart';

export 'language.dart' show questionLanguage, pick;

/// Everything the answerer says to the model or the user, by language.
/// A language without its own entry uses English, told to answer in the
/// question's language (better: add an entry, and package texts for it).
class AnswerTexts {
  const AnswerTexts({
    required this.instruction,
    required this.noSource,
    required this.sources,
    required this.question,
    required this.foreignNote,
    required this.cprNote,
    required this.cprUnclearNote,
  });

  final String instruction, noSource, sources, question, foreignNote;

  /// Goes with the pages on CPR ([cprPages]): the question may be about
  /// someone who is awake, in words the app does not know.
  final String cprNote;

  /// After [cprNote] when it is not clear whether the person is awake
  /// ([speakOfBothCases]): the answer then speaks of both cases. Without it
  /// the AI told people how to do compressions on a child who was singing.
  final String cprUnclearNote;

  static AnswerTexts of(String lang) =>
      _texts[lang] ??
      AnswerTexts(
        instruction:
            '${_texts['en']!.instruction} Answer in the language of the '
            'question (language code "$lang").',
        noSource: _texts['en']!.noSource,
        sources: _texts['en']!.sources,
        question: _texts['en']!.question,
        foreignNote: _texts['en']!.foreignNote,
        cprNote: _texts['en']!.cprNote,
        // Without the English words to start with.
        cprUnclearNote:
            'Answer for both cases, in the language of the question: what to '
            'do if the person does not respond now, and no chest compressions '
            'if they are awake now.',
      );

  /// Every "no answer" text, to recognise it in any language.
  static Iterable<String> get allNoSource =>
      _texts.values.map((t) => t.noSource);
}

/// How long this device took to read the sources before the last answer's
/// first word: the answer card's estimate for the next one.
final lastReadingTime = ValueNotifier<Duration?>(null);

const _texts = <String, AnswerTexts>{
  'ja': AnswerTexts(
    instruction:
        'あなたは日本の防災とアウトドアの安全について答えるアシスタントです。'
        '必ず、与えられた資料に書かれていることだけを使って、日本語で答えてください。'
        'いちばん大切なことから、3文以内で短く答えてください。'
        '文の終わりに、根拠にした資料の番号を [1] のように付けてください。'
        '資料に答えが書かれていない場合は「資料に答えがありません」とだけ答えてください。'
        '自分の知識で補ったり、資料にない数字や手順を足したりしないでください。',
    noSource: '資料に答えがありません',
    sources: '資料',
    question: '質問',
    foreignNote:
        '海外の資料も含まれています。すべての資料を組み合わせて答えてください。'
        '日本の資料と海外の資料の内容が違う場合は、日本の資料に従ってください。'
        '電話番号、法律、窓口などは海外の資料から使わないでください。',
    cprNote:
        '胸骨圧迫とAEDは、反応がない人だけのものです。話している人、'
        '自分で動いている人、目が覚めている人には行いません。',
    cprUnclearNote:
        '答えは次の2文で始めてください。1文目は「今、反応がない場合は」で始め、119番通報と'
        'AEDの手配をし、普段どおりの呼吸がなければ胸骨圧迫を始めると書きます。'
        '2文目は「今、話したり動いたりしている場合は」で始め、胸骨圧迫はしないと書きます。',
  ),
  'en': AnswerTexts(
    instruction:
        'You answer questions about disaster preparedness and outdoor safety in Japan. '
        'Use only what the given sources say. Answer in plain English, '
        'in at most three short sentences, most important first. '
        'End each sentence with the number of the source you used, like [1]. '
        'If the sources do not answer the question, reply only: "No answer in the sources." '
        'Do not add facts, numbers or steps that are not in the sources.',
    noSource: 'No answer in the sources.',
    sources: 'Sources',
    question: 'Question',
    foreignNote:
        'Some sources are from abroad. Combine all sources. Where a '
        'Japanese source and a foreign one disagree, follow the '
        'Japanese one. Do not take phone numbers, laws or services '
        'from foreign sources.',
    cprNote:
        'Chest compressions and an AED are only for a person who does not '
        'respond, never for someone who is awake, talks or moves on their own.',
    cprUnclearNote:
        'Begin the answer with these two sentences. Start the first with "If the person does not '
        'respond now," and say to call 119, send for an AED and start chest '
        'compressions if there is no normal breathing. Start the second with '
        '"If they are awake now," and say not to do chest compressions.',
  ),
};

/// Starts the technical note added to an answer that broke off. It is not
/// the AI's text and can hold a file path, so reports leave it out.
const answerErrorMark = '\n[error: ';

/// What the app shows for one question.
class GroundedAnswer {
  /// [lang] when already known (from a base computer); otherwise from
  /// the question, with [appLang] deciding between Latin-script languages.
  GroundedAnswer(this.question, {String? lang, String appLang = 'en'})
    : lang = lang ?? questionLanguage(question, appLang: appLang);

  final String question;
  final String lang;

  /// The Japanese search query used for an English question.
  String? searchQuery;

  /// Name of the base computer that answered, if not this device.
  String? answeredBy;

  /// While a base has the question: how many it answers first (0: it is on
  /// this one), or null when not known. Only shown, never saved.
  int? aheadInLine;

  /// The base that answered was not checked by its QR code: it may not be
  /// the base it says it is (anything on the Wi-Fi can answer).
  bool baseUnchecked = false;

  /// The base was checked by its QR code, but did not sign this answer
  /// (an older base app, or the signature was taken off on the way).
  bool baseUnsigned = false;

  /// The base's answer to this question was refused for its signature
  /// (not the one from its QR code, or missing from a base that signs):
  /// this answer is the phone's own.
  bool baseRefused = false;

  /// Built from the guides (by the answerer here or on a base), so its
  /// sources and warnings are shown. False for the model alone (`BARE`)
  /// and for the note that the guides could not be loaded. Kept per
  /// answer: an old answer keeps its sources and warnings while the
  /// guides reload (lychnion/lychnion#65).
  bool fromGuides = true;

  /// Result of the relevance check: false means the passages are related but
  /// do not answer the question, so no answer was generated.
  bool? judgedRelevant;

  bool get relatedOnly => judgedRelevant == false;

  /// The answer itself says part of the question is not in the sources
  /// (e.g. 「対処法についての記載はありません」). Spike 4: this caught the
  /// near-topic answers that the yes/no check missed.
  bool get admitsGap => isGrounded && _gap.hasMatch(text);

  static final _gap = RegExp(
    r'(記述|記載|情報|説明)(は|が)?(資料に)?(ありません|ない)|(記載|記述)されていません|書かれていません|書かれていない|資料にはありません'
    r'|not (mention|state|say|contain|cover)|do(es)? not (mention|state|say|contain|cover)|no information',
    caseSensitive: false,
  );
  List<Alert> alerts = [];
  List<Hit> hits = [];
  String text = '';
  AnswerStats? stats;

  /// Where the user was when it was answered (ISO 3166), to tell a source
  /// from abroad; null when not known, as for conversations saved before
  /// this was kept: then there is no [waterTotal].
  String? userRegion;

  /// The amount of water the question asks for, multiplied by the app from
  /// a guide's figure; null for most questions. With it, the answer is this
  /// sum and [waterPassage], and no text of the AI is shown, whatever
  /// [text] holds (an older base may have sent one).
  ///
  /// Worked out from the question and the passages, so saved answers and
  /// those from a base have it too. Kept until the passages change: the
  /// card asks for it at every build.
  WaterTotal? get waterTotal {
    final region = userRegion;
    if (!fromGuides || region == null) return null;
    final now = (hits, hits.length, region);
    if (_waterFrom != now) {
      _waterFrom = now;
      _water = WaterTotal.of(question, hits, lang: lang, userRegion: region);
    }
    return _water;
  }

  WaterTotal? _water;
  (List<Hit>, int, String)? _waterFrom;

  /// The passage the figure of [waterTotal] is from.
  Passage? get waterPassage => switch (waterTotal) {
    final w? => hits[w.passage - 1].passage,
    null => null,
  };

  /// Passage numbers (1-based, as given to the model) that the answer cites:
  /// [1], [1][2], and also [1, 2] or [1、2] (seen on the Pixel 5a).
  Set<int> get citedNumbers => {
    for (final m in citation.allMatches(text))
      for (final n in RegExp(r'\d+').allMatches(m.group(0)!))
        int.parse(n.group(0)!),
  };

  /// One citation mark: [1], [1, 2], [1,2], [1、2].
  static final citation = RegExp(r'\[\d{1,2}(?:\s*[,、，]\s*\d{1,2})*\]');

  /// Citations that point to a passage the model was not given.
  Set<int> get invalidCitations =>
      citedNumbers.where((n) => n < 1 || n > hits.length).toSet();

  List<Hit> get citedHits => [
    for (final n in citedNumbers.toList()..sort())
      if (n >= 1 && n <= hits.length) hits[n - 1],
  ];

  bool get saysNoSource {
    final t = text.toLowerCase();
    return AnswerTexts.allNoSource.any(
      (n) => t.contains(n.toLowerCase().replaceAll('.', '')),
    );
  }

  /// The check the UI relies on: an answer without valid citations is not shown as fact.
  bool get isGrounded =>
      !saysNoSource && citedHits.isNotEmpty && invalidCitations.isEmpty;

  Map<String, Object?> toJson() => {
    'q': question,
    'lang': lang,
    if (searchQuery != null) 'search_query': searchQuery,
    if (answeredBy != null) 'answered_by': answeredBy,
    if (baseUnchecked) 'base_unchecked': true,
    if (baseUnsigned) 'base_unsigned': true,
    if (baseRefused) 'base_refused': true,
    if (judgedRelevant != null) 'judged_relevant': judgedRelevant,
    'alerts': [for (final a in alerts) a.id],
    'retrieved': [
      for (final h in hits)
        {
          'id': h.passage.id,
          'source': h.passage.source.id,
          'score': double.parse(h.score.toStringAsFixed(4)),
          if (h is RankedHit) 'cos': double.parse(h.cosine.toStringAsFixed(3)),
        },
    ],
    'a': text,
    'water_total': ?waterTotal?.total,
    'cited': citedNumbers.toList()..sort(),
    'invalid_citations': invalidCitations.toList(),
    'grounded': isGrounded,
    'admits_gap': admitsGap,
    'no_source': saysNoSource || hits.isEmpty,
    ...?stats?.toJson(),
  };
}

class GroundedAnswerer {
  GroundedAnswerer(
    this.llm,
    this.package, {
    this.hybrid,
    this.checkRelevance = false,
    this.topK = 4,
    this.help,
    this.helpHybrid,
  }) : retriever = Retriever(package);

  /// The app's own help (AppHelp), searched only for questions about the
  /// app ([isAppQuestion]); null: none.
  final KnowledgePackage? help;

  /// Vector search over [help], when the search model is loaded.
  final HybridRetriever? helpHybrid;

  /// How many passages the model reads. Reading is the slow part on phones.
  final int topK;

  /// Ask the model first whether the passages answer the question at all.
  final bool checkRelevance;

  final LocalLlm llm;
  final KnowledgePackage package;
  final Retriever retriever;

  /// Vector + keyword search; falls back to keywords only when null.
  final HybridRetriever? hybrid;

  /// Where the user is (ISO 3166, e.g. 'JP' or 'JP-13'): more local
  /// sources rank a little higher, foreign ones are labelled.
  String userRegion = 'JP';

  /// Fills [answer] step by step; [onUpdate] is called as tokens arrive.
  Future<void> answer(GroundedAnswer answer, void Function() onUpdate) async {
    final q = answer.question;
    final lang = answer.lang;
    final say = AnswerTexts.of(lang);
    answer.userRegion = userRegion;
    retriever.userRegion = userRegion;
    hybrid?.userRegion = userRegion;
    // An amount of water needs no model, not even to translate the
    // question for the keyword search.
    if (lang != 'ja' && hybrid == null && readWaterQuestion(q) != null) {
      answer.hits = retriever.search(_waterSearch, limit: topK);
      if (_calculated(answer)) {
        answer.alerts = safetyLines(
          package.alerts,
          package.alerts.where((a) => a.matches(q)).toList(),
          [q],
        );
        onUpdate();
        return;
      }
    }
    // Vector search is multilingual: an English question finds Japanese
    // passages as it is. Translating first cost 6-10 s on a Pixel 5a and
    // went wrong at times ("avalanche" became 「あらわせ」). Keyword search
    // alone (no search model installed) still needs a Japanese question.
    final search = lang != 'ja' && hybrid == null ? await _toJapanese(q) : q;
    if (search != q) answer.searchQuery = search;
    // Hazards first: a question that matches one starts with its safety
    // line, also when it has an app word in it (「ベースキャンプ」,
    // "offline"; lychnion/lychnion#77).
    final matched = package.alerts
        .where((a) => a.matches(q) || a.matches(search))
        .toList();
    // "Cool the body" is harmful for a person who is cold, "wrap up" for
    // one who is too hot.
    final alerts = safetyLines(package.alerts, matched, [q, search]);
    // Questions about the app itself: from the app's help, without safety
    // lines; other questions never see help passages.
    if (help case final h?
        when matched.isEmpty && (isAppQuestion(q) || isAppQuestion(search))) {
      final hits = helpHybrid != null
          ? await helpHybrid!.search(
              search,
              limit: topK,
              original: q,
              lang: lang,
            )
          : Retriever(h).search(search, limit: topK);
      if (hits.isNotEmpty) {
        answer.hits = hits;
        onUpdate();
        await _generate(answer, lang, say, onUpdate);
        return;
      }
    }
    answer.alerts = alerts;
    final asked = [q, search];
    // The pages the safety lines come from lead, before pages about another
    // danger. The lines match on the hazard's own words; the search also
    // weighs the rest of the question: "Thunder in the mountains: what
    // should I do?" found the volcano page's "What should I do when…" and
    // not the lightning page, and the answer below the thunder lines was
    // about eruptions.
    final linePageFits = sameAnimal(asked, orNone: true);
    final leading = [
      for (final line in alerts)
        if (package.passageOf(line) case final p? when linePageFits(p)) p.id,
    ];
    final fits = sameAnimal(asked);
    // For a person who is cold no page that says to cool them, from any guide
    // and also without a line. For one who is too hot no page that says to
    // warm them.
    final cold = aboutColdPerson(asked, alerts);
    final hot = aboutHotPerson(asked, alerts);
    final read = cold ? textForColdPerson : null;
    bool safe(Passage p) =>
        !(cold && coolingPage(p)) && !(hot && warmingPage(p));
    bool keep(Passage p) => safe(p) && (fits(p) || leading.contains(p.id));
    final other = otherDanger(asked, alerts);
    // Without a line the animal check comes after the search, and the
    // places it empties stay empty: with a fourth snake passage in place of
    // one about something else, the model found "no answer" to a snake bite.
    final early = alerts.isNotEmpty
        ? keep
        : cold || hot
        ? safe
        : null;
    var found = hybrid != null
        ? await hybrid!.search(
            search,
            limit: topK,
            original: q,
            lang: lang,
            leading: leading,
            keep: early,
            other: other,
          )
        : retriever.search(
            search,
            limit: topK,
            leading: leading,
            keep: early,
            other: other,
          );
    // For a prompt that is too long: what goes last and what goes first.
    var vital = <int>{};
    var added = <int>{};
    var needed = <int>{};
    if (addColdPages(asked, alerts)) {
      final query = '$search $warmingSearch';
      bool onCold(Passage p) => keep(p) && coldPage(p);
      List<Hit> more;
      try {
        more = hybrid != null
            ? await hybrid!.search(query, limit: topK, lang: lang, keep: onCold)
            : retriever.search(query, limit: topK, keep: onCold);
      } on PromptTooLong {
        // The question alone just fitted the search model.
        more = const [];
      }
      final named = namedIllnessPage(asked);
      final danger = sameDangerPage(alerts);
      bool first(Passage p) =>
          urgentPage(p) ||
          named(p) ||
          danger(p) ||
          leading.contains(p.id) && !coldPage(p);
      final own = {for (final h in found) h.passage.id};
      found = withColdPages(found, more, first: first);
      vital = {
        for (final h in found)
          if (first(h.passage)) h.passage.id,
      };
      added = {
        for (final h in found)
          if (!own.contains(h.passage.id)) h.passage.id,
      };
    }
    // How to help someone who does not respond. Their own words (drowned,
    // collapsed, blue lips) find other pages, or none.
    final cpr = cprPages(package, alerts);
    final cprIds = {for (final p in cpr) p.id};
    if (cpr.isNotEmpty) {
      final own = {for (final h in found) h.passage.id: h};
      // As the lines stand: out of the exhaust or the avalanche's way first.
      final before = leading.takeWhile((id) => id != cpr.first.id).toSet();
      final others = found.where((h) => !cprIds.contains(h.passage.id));
      found = [
        ...others.where((h) => before.contains(h.passage.id)),
        for (final p in cpr) own[p.id] ?? Hit(p, 0),
        ...others.where((h) => !before.contains(h.passage.id)),
      ];
      vital = {...vital, ...cprIds};
      // Someone cold who does not respond needs both: one page on warming
      // stays longer than those on neither.
      needed = {
        if (addColdPages(asked, alerts))
          for (final h in found.where((h) => coldPage(h.passage)).take(1))
            h.passage.id,
      };
    }
    // A line's page alone is no answer about the animal: a snake bite in a
    // thunderstorm must not be answered from the lightning page. For someone
    // who does not respond after a bite, the pages on CPR are an answer.
    answer.hits = [
      if (cpr.isNotEmpty || found.any((h) => fits(h.passage)))
        for (final h in found)
          if (keep(h.passage) || cprIds.contains(h.passage.id)) h,
    ];
    final calculated = _calculated(answer);
    onUpdate();
    if (calculated) return;
    if (answer.hits.isEmpty) {
      // Nothing relevant in the package: do not let the model guess.
      answer.text = say.noSource;
      onUpdate();
      return;
    }
    if (checkRelevance) {
      answer.judgedRelevant = await _answersQuestion(
        search,
        answer.hits,
        read: read,
      );
      if (answer.relatedOnly) {
        // Related but not an answer: show the passages, do not generate.
        answer.text = say.noSource;
        onUpdate();
        return;
      }
    }
    await _generate(
      answer,
      lang,
      say,
      onUpdate,
      leading: leading,
      vital: vital,
      added: added,
      fits: fits,
      read: read,
      needed: needed,
      cpr: cpr.isNotEmpty,
      bothCases: cpr.isNotEmpty && speakOfBothCases(asked, alerts),
    );
  }

  /// The passages for a person to warm: all those [found] for the question,
  /// and up to two of those on hypothermia ([more]), both best first.
  ///
  /// Added, never in place of others: the cold may not be the only danger,
  /// and no rule can tell which of the others matters ("do not leave the
  /// car", "stay where you are", altitude sickness). When the prompt gets too
  /// long, the added ones go first ([fewer]).
  ///
  /// Those [first] (of the safety lines, on what cannot wait, on an illness
  /// the question names) lead.
  @visibleForTesting
  static List<Hit> withColdPages(
    List<Hit> found,
    List<Hit> more, {
    required bool Function(Passage) first,
  }) {
    // A page that both found keeps the score it has for the question.
    final own = {for (final h in found) h.passage.id: h};
    final ids = <int>{};
    return [
      for (final h in [
        ...found.where((h) => first(h.passage)),
        ...more.take(2).map((h) => own[h.passage.id] ?? h),
        ...found,
      ])
        if (ids.add(h.passage.id)) h,
    ];
  }

  /// [hits] without the one the answer needs least, for a prompt that is
  /// too long; null when none can go. That is the one with the lowest
  /// score, but the closest in meaning ([RankedHit.cosine], see [arrange])
  /// and the pages of the safety lines ([leading]) only after the others.
  /// Those on another danger ([vital]) stay longer than the closest, but not
  /// than those of the lines, and longer than those [needed] beside them.
  /// Those [added] by a search of their own go first: their scores say
  /// nothing about the question, and it may be about more than the cold.
  /// The only passage that [fits] the question's animal always stays: the
  /// others alone are no answer.
  @visibleForTesting
  static List<Hit>? fewer(
    List<Hit> hits, {
    List<int> leading = const [],
    Set<int> vital = const {},
    Set<int> added = const {},
    Set<int> needed = const {},
    bool Function(Passage)? fits,
  }) {
    if (hits.length < 2) return null;
    final fitting = [
      for (final h in hits)
        if (fits?.call(h.passage) ?? true) h,
    ];
    final closest = hits
        .whereType<RankedHit>()
        .where((h) => !added.contains(h.passage.id))
        .fold<RankedHit?>(
          null,
          (a, b) => a == null || b.cosine > a.cosine ? b : a,
        );
    int keep(Hit h) => leading.contains(h.passage.id)
        ? 4
        : vital.contains(h.passage.id)
        ? 3
        : needed.contains(h.passage.id)
        ? 2
        : added.contains(h.passage.id)
        ? -1
        : h == closest
        ? 1
        : 0;
    // Typed: [hits] can be a list of RankedHit, whose reduce takes only those.
    final free = <Hit>[
      for (final h in hits)
        if (fitting.length != 1 || h != fitting.single) h,
    ];
    final drop = free.reduce((a, b) {
      final byKind = keep(a).compareTo(keep(b));
      return (byKind != 0 ? byKind : a.score.compareTo(b.score)) < 0 ? a : b;
    });
    return [
      for (final h in hits)
        if (h != drop) h,
    ];
  }

  static const _waterSearch = '飲料水の備蓄は1人1日何リットル？';

  /// Whether the app answers by its own sum ([GroundedAnswer.waterTotal]),
  /// without the model. [GroundedAnswer.text] then holds the sum and the
  /// passage for apps that do not know this kind of answer: older ones
  /// asking this base.
  bool _calculated(GroundedAnswer answer) {
    final w = answer.waterTotal, p = answer.waterPassage;
    if (w == null || p == null) return false;
    final passage = '${p.textIn(answer.lang)} [${w.passage}]';
    final ja = answer.lang == 'ja', days = w.days;
    String count(int n, String one) => ja
        ? '$n${one == 'day' ? '日' : '人'}'
        : n == 1
        ? '1 $one'
        : '$n ${one == 'day' ? 'days' : 'people'}';
    final sum =
        '${w.rate} L × ${count(w.people, 'person')}'
        '${days == null ? '' : ' × ${count(days, 'day')}'} = '
        '${ja && days == null ? '1日' : ''}${w.total} L'
        '${!ja && days == null ? ' a day' : ''}';
    answer.text =
        '${ja ? '目安（アプリが計算）' : 'As a guide, calculated by the app'}: '
        '$sum\n\n$passage';
    return true;
  }

  Future<void> _generate(
    GroundedAnswer answer,
    String lang,
    AnswerTexts say,
    void Function() onUpdate, {
    List<int> leading = const [],
    Set<int> vital = const {},
    Set<int> added = const {},
    Set<int> needed = const {},
    bool Function(Passage)? fits,
    String Function(Passage, String)? read,
    bool cpr = false,
    bool bothCases = false,
  }) async {
    // The passages that may be used: all, less those too long on their own.
    var usable = answer.hits;
    while (true) {
      await llm.newChat(systemInstruction: say.instruction);
      try {
        await for (final t in llm.ask(
          _prompt(
            answer.question,
            answer.hits,
            lang,
            userRegion: userRegion,
            read: read,
            cpr: cpr,
            bothCases: bothCases,
          ),
          onDone: (s) {
            answer.stats = s;
            lastReadingTime.value = s.timeToFirstToken;
          },
        )) {
          answer.text += t;
          onUpdate();
        }
        return;
      } on PromptTooLong {
        // Long passages (another publisher's guide) or a long question:
        // answer from fewer passages rather than not at all.
        if (answer.text.isNotEmpty) rethrow;
        var less = fewer(
          answer.hits,
          leading: leading,
          vital: vital,
          added: added,
          needed: needed,
          fits: fits,
        );
        if (less == null) {
          // The last one does not fit even alone: try the others.
          final alone = answer.hits.single;
          usable = [
            for (final h in usable)
              if (h != alone) h,
          ];
          if (!usable.any((h) => fits?.call(h.passage) ?? true)) rethrow;
          less = usable;
        }
        answer.hits = less;
        onUpdate();
      }
    }
  }

  /// Short yes/no call. Always in Japanese: the passages are Japanese and
  /// English questions are already translated for the search.
  Future<bool> _answersQuestion(
    String question,
    List<Hit> hits, {
    String Function(Passage, String)? read,
  }) async {
    await llm.newChat(
      systemInstruction:
          'あなたは、資料が質問に答えているかを判定します。'
          '「はい」か「いいえ」だけで答えてください。',
      maxOutputTokens: 8,
    );
    final b =
        StringBuffer(
            _prompt(question, hits, 'ja', userRegion: userRegion, read: read),
          )
          ..writeln()
          ..writeln(
            'この資料を使って、この質問に答えられますか？'
            '資料が質問と違う状況について書いている場合'
            '（例：出会わないための予防策しかなく、出会ったときの対処がない。'
            '別の災害や別の場所の話。）は「いいえ」です。'
            '一部でも質問に答えられる場合は「はい」です。'
            '「はい」か「いいえ」だけで答えてください。',
          );
    final reply = StringBuffer();
    await for (final t in llm.ask(b.toString())) {
      reply.write(t);
    }
    final r = reply.toString().toLowerCase();
    if (r.contains('いいえ') || r.startsWith('no')) return false;
    return true; // "はい", or unclear: do not block the answer
  }

  static final _saysCold = RegExp(
    r'\b(cold|colder|chilled)\b',
    caseSensitive: false,
  );
  static final _saysHot = RegExp(r'\b(hot|hotter)\b', caseSensitive: false);

  /// What "cold" and "hot" mean, only for a question with these words: "my
  /// baby is cold" became a baby with a cold or a fever, and "dad is hot" a
  /// handsome one. With every question the small model answered some Chinese
  /// ones instead of translating them. 暑い, not 熱い: the heat stroke line
  /// knows the second only with 体が.
  static String _coldOrHot(String question) {
    final cold = _saysCold.hasMatch(question);
    final hot = _saysHot.hasMatch(question);
    if (!cold && !hot) return '';
    return 'It may be about someone in danger: '
        '${cold ? 'a person or body that is "cold" is 冷たい or 寒い. ' : ''}'
        '${hot ? 'a person who is "hot" is 暑い. ' : ''}';
  }

  Future<String> _toJapanese(String question) async {
    await llm.newChat(
      systemInstruction:
          "Translate the user's question into natural Japanese. "
          '${_coldOrHot(question)}'
          'Reply with the Japanese question only, nothing else.',
      maxOutputTokens: 128,
    );
    final b = StringBuffer();
    await for (final t in llm.ask(question)) {
      b.write(t);
    }
    final ja = b.toString().trim();
    return ja.isEmpty ? question : ja;
  }

  static String _prompt(
    String question,
    List<Hit> hits,
    String lang, {
    String userRegion = 'JP',
    String Function(Passage, String)? read,
    bool cpr = false,
    bool bothCases = false,
  }) {
    final say = AnswerTexts.of(lang);
    final b = StringBuffer('${say.sources}:\n');
    var foreign = false;
    for (var i = 0; i < hits.length; i++) {
      final p = hits[i].passage;
      final label = foreignLabel(p.source, userRegion, lang: lang);
      foreign |= label != null;
      // Each question reads the passages in its own language, translated
      // when the package was built: the phone model never translates.
      final heading = p.headingIn(lang);
      b.writeln(
        '[${i + 1}] ${p.source.publisher}「${p.source.title}」'
        '${heading.isEmpty ? '' : ' / $heading'}'
        '${label == null ? '' : ' [$label]'}',
      );
      final text = p.textIn(lang);
      b.writeln(read?.call(p, text) ?? text);
      b.writeln();
    }
    if (foreign) {
      // Combine both; only where they disagree does the local one win.
      b.writeln(say.foreignNote);
      b.writeln();
    }
    if (cpr) {
      b.writeln(say.cprNote);
      if (bothCases) b.writeln(say.cprUnclearNote);
      b.writeln();
    }
    b.writeln('${say.question}: $question');
    return b.toString();
  }
}
