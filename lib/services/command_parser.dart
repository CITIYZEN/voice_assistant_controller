import '../models/custom_scene.dart';

// Data model encapsulating the parsed command details and metadata.
class CommandResult {
  // Primary serial command token sent to Arduino or ESP32 (e.g., 'R1_ON', 'RGB_RED').
  final String token;

  // Ordered list of tokens to execute (1 token for built-ins/aliases, 1+ for custom scenes).
  final List<String> tokens;

  // Spoken phrase that triggered this command detection.
  final String matchedPhrase;

  // Human-readable description of the executed action or scene.
  final String description;

  // Category of the device affected (e.g., 'Relay', 'RGB', 'Master', 'Scene').
  final String category;

  // Constructor initializing all required fields for a command result.
  const CommandResult({
    required this.token,
    List<String>? tokens,
    required this.matchedPhrase,
    required this.description,
    required this.category,
  }) : tokens = tokens ?? const [];

  // Resolved non-empty token list ensuring single-token callers always have [token].
  List<String> get resolvedTokens => tokens.isNotEmpty ? tokens : [token];
}

// Read-only metadata item exposed to the UI Voice Command Guide.
class CommandGuideItem {
  final String token;
  final String description;
  final String category;
  final List<String> englishPhrases;
  final List<String> arabicPhrases;

  const CommandGuideItem({
    required this.token,
    required this.description,
    required this.category,
    required this.englishPhrases,
    required this.arabicPhrases,
  });
}

// Internal representation of a voice command rule mapping keywords to tokens.
class _VoiceCommandRule {
  final String token;
  final String description;
  final String category;
  final List<String> englishPhrases;
  final List<String> arabicPhrases;

  const _VoiceCommandRule({
    required this.token,
    required this.description,
    required this.category,
    required this.englishPhrases,
    required this.arabicPhrases,
  });
}

// CommandParser maps spoken English, Egyptian Arabic, and Franco-Arabic inputs to Arduino Serial tokens.
class CommandParser {
  // Priority 1: SECTION C (Master Controls)
  // Priority 2: SECTION B (RGB LED Mood Lighting)
  // Priority 3: SECTION A (Relay Appliances)
  static const List<_VoiceCommandRule> _rules = [
    // -------------------------------------------------------------
    // PRIORITY 1 - SECTION C: MASTER CONTROLS
    // -------------------------------------------------------------
    _VoiceCommandRule(
      token: 'ALL_ON',
      description: 'Master Control: Turn All Devices ON',
      category: 'Master',
      englishPhrases: [
        'turn everything on',
        'turn all on',
        'turn all devices on',
        'all on',
        'everything on',
        'turn on everything',
        'shaghal kol haga',
        'shaghal kol 7aga',
        'eftah kol haga',
        'eftah kol 7aga',
        'iftah kol haga',
        'iftah kol 7aga',
        'shaghal el kol',
        'eftah el kol',
        'kollo on',
        'kolo on',
      ],
      arabicPhrases: [
        'شغل كل حاجه',
        'افتح كل حاجه',
        'شغل الكل',
        'افتح الكل',
        'شغل كله',
        'افتح كله',
        'ولع كل حاجه',
      ],
    ),
    _VoiceCommandRule(
      token: 'ALL_OFF',
      description: 'Master Control: Turn All Devices OFF (Goodnight)',
      category: 'Master',
      englishPhrases: [
        'turn everything off',
        'turn all off',
        'turn all devices off',
        'all off',
        'everything off',
        'turn off everything',
        'goodnight',
        'good night',
        'sleep mode',
        'itfi kol haga',
        'itfi kol 7aga',
        'etfi kol haga',
        'etfi kol 7aga',
        'eqfel kol haga',
        'eqfel kol 7aga',
        'e2fel kol haga',
        'ekfel kol haga',
        'itfi el kol',
        'etfi el kol',
        'eqfel el kol',
        'kollo off',
        'kolo off',
        'tisbah ala kheir',
        'tesbah ala kheir',
        'tisba7 3la 5air',
      ],
      arabicPhrases: [
        'اطفي كل حاجه',
        'اقفل كل حاجه',
        'اطفي الكل',
        'اقفل الكل',
        'اطفي كله',
        'اقفل كله',
        'طفي كله',
        'طفي كل حاجه',
        'تصبح علي خير',
        'تصبح على خير',
        'وضع النوم',
      ],
    ),

    // -------------------------------------------------------------
    // PRIORITY 2 - SECTION B: RGB LED MOOD LIGHTING CONTROLS
    // -------------------------------------------------------------
    _VoiceCommandRule(
      token: 'RGB_OFF',
      description: 'RGB LED: Turn Off Mood Lighting',
      category: 'RGB',
      englishPhrases: [
        'turn off rgb',
        'rgb off',
        'turn off mood light',
        'turn off led',
        'turn off colors',
        'turn off the red light',
        'turn off red light',
        'turn off the green light',
        'turn off green light',
        'turn off the blue light',
        'turn off blue light',
        'turn off the white light',
        'turn off white light',
        'red light off',
        'green light off',
        'blue light off',
        'white light off',
        'itfi el led',
        'etfi el led',
        'eqfel el led',
        'e2fel el led',
        'itfi el alwan',
        'etfi el alwan',
        'eqfel el alwan',
        'itfi enoor el melawen',
        'etfi enoor el melawen',
        'itfi el noor el melawen',
        'etfi el noor el melawen',
      ],
      arabicPhrases: [
        'اطفي النور الملون',
        'اقفل النور الملون',
        'طفي النور الملون',
        'اطفي النور الاحمر',
        'اقفل النور الاحمر',
        'اطفي النور الاخضر',
        'اقفل النور الاخضر',
        'اطفي النور الازرق',
        'اقفل النور الازرق',
        'اطفي النور الابيض',
        'اقفل النور الابيض',
        'اطفي الالوان',
        'اقفل الالوان',
        'اطفي الليد',
        'اقفل الليد',
        'طفي الليد',
      ],
    ),
    _VoiceCommandRule(
      token: 'RGB_RED',
      description: 'RGB LED: Red Mood Lighting',
      category: 'RGB',
      englishPhrases: [
        'turn on the red light',
        'turn on red light',
        'red light',
        'red color',
        'change to red',
        'make it red',
        'set red',
        'red led',
        'noor ahmar',
        'noor a7mar',
        'lawn ahmar',
        'shaghal el ahmar',
        'eftah el ahmar',
        'iftah el ahmar',
      ],
      arabicPhrases: [
        'شغل النور الاحمر',
        'افتح النور الاحمر',
        'نور احمر',
        'لون احمر',
        'خليه احمر',
        'شغل الاحمر',
        'ليد احمر',
        'اضاءه حمرا',
        'نور احمر هادي',
      ],
    ),
    _VoiceCommandRule(
      token: 'RGB_GREEN',
      description: 'RGB LED: Green Mood Lighting',
      category: 'RGB',
      englishPhrases: [
        'turn on the green light',
        'turn on green light',
        'green light',
        'green color',
        'change to green',
        'make it green',
        'set green',
        'green led',
        'noor akhdar',
        'noor a5dar',
        'lawn akhdar',
        'shaghal el akhdar',
        'eftah el akhdar',
        'iftah el akhdar',
      ],
      arabicPhrases: [
        'شغل النور الاخضر',
        'افتح النور الاخضر',
        'نور اخضر',
        'لون اخضر',
        'خليه اخضر',
        'شغل الاخضر',
        'ليد اخضر',
        'اضاءه خضرا',
      ],
    ),
    _VoiceCommandRule(
      token: 'RGB_BLUE',
      description: 'RGB LED: Blue Mood Lighting',
      category: 'RGB',
      englishPhrases: [
        'turn on the blue light',
        'turn on blue light',
        'blue light',
        'blue color',
        'change to blue',
        'make it blue',
        'set blue',
        'blue led',
        'noor azraq',
        'noor azra2',
        'noor azrak',
        'lawn azraq',
        'shaghal el azraq',
        'eftah el azraq',
        'iftah el azraq',
      ],
      arabicPhrases: [
        'شغل النور الازرق',
        'افتح النور الازرق',
        'نور ازرق',
        'لون ازرق',
        'خليه ازرق',
        'شغل الازرق',
        'ليد ازرق',
        'اضاءه زرقا',
      ],
    ),
    _VoiceCommandRule(
      token: 'RGB_WHITE',
      description: 'RGB LED: White Ambient Lighting',
      category: 'RGB',
      englishPhrases: [
        'turn on the white light',
        'turn on white light',
        'white light',
        'white color',
        'change to white',
        'make it white',
        'set white',
        'white led',
        'noor abyad',
        'lawn abyad',
        'shaghal el abyad',
        'eftah el abyad',
        'iftah el abyad',
      ],
      arabicPhrases: [
        'شغل النور الابيض',
        'افتح النور الابيض',
        'نور ابيض',
        'لون ابيض',
        'خليه ابيض',
        'شغل الابيض',
        'ليد ابيض',
        'اضاءه بيضا',
      ],
    ),
    _VoiceCommandRule(
      token: 'RGB_CYCLE',
      description: 'RGB LED: Party Mode (Dynamic Rainbow Cycle)',
      category: 'RGB',
      englishPhrases: [
        'party mode',
        'color cycle',
        'rainbow mode',
        'party lights',
        'cycle colors',
        'disco mode',
        'mode el hafleh',
        'shaghal el hafleh',
        'alwan motaghayerah',
        'alwan motaghaira',
        'shaghal el disco',
      ],
      arabicPhrases: [
        'وضع الحفله',
        'الوان متغيره',
        'الوان متغيرة',
        'الوان الطيف',
        'مود الحفله',
        'شغل الحفله',
        'الوان متحركه',
        'شغل الديسكو',
      ],
    ),

    // -------------------------------------------------------------
    // PRIORITY 3 - SECTION A: RELAY APPLIANCES (Light, Fan, Plug/TV)
    // -------------------------------------------------------------
    _VoiceCommandRule(
      token: 'R1_ON',
      description: 'Relay 1 ON: Living Room Light (Pin D7)',
      category: 'Relay',
      englishPhrases: [
        'turn on the light',
        'turn on light',
        'light on',
        'lights on',
        'turn light on',
        'switch on light',
        'turn on room light',
        'iftah enoor',
        'iftah el noor',
        'iftah elnoor',
        'eftah enoor',
        'eftah el noor',
        'eftah elnoor',
        'shaghal enoor',
        'shaghal el noor',
        'shaghal elnoor',
        'sha8al enoor',
        'sha8al el noor',
        'walla3 enoor',
        'walla3 el noor',
        'wala3 el noor',
        'shaghal noor el oda',
        'iftah noor el oda',
        'eftah noor el oda',
        'noor on',
        'el noor on',
        'enoor on',
      ],
      arabicPhrases: [
        'شغل نور الاوضه',
        'افتح نور الاوضه',
        'ولع نور الاوضه',
        'شغل الاضاءه',
        'افتح الاضاءه',
        'شغل النور',
        'افتح النور',
        'ولع النور',
        'نور اون',
        'شغل اللمبه',
        'افتح اللمبه',
      ],
    ),
    _VoiceCommandRule(
      token: 'R1_OFF',
      description: 'Relay 1 OFF: Living Room Light (Pin D7)',
      category: 'Relay',
      englishPhrases: [
        'turn off the light',
        'turn off light',
        'light off',
        'lights off',
        'turn light off',
        'switch off light',
        'turn off room light',
        'itfi enoor',
        'itfi el noor',
        'itfi elnoor',
        'etfi enoor',
        'etfi el noor',
        'etfi elnoor',
        'eqfel enoor',
        'eqfel el noor',
        'eqfel elnoor',
        'ekfel enoor',
        'ekfel el noor',
        'e2fel enoor',
        'e2fel el noor',
        'itfi noor el oda',
        'etfi noor el oda',
        'eqfel noor el oda',
        'noor off',
        'el noor off',
        'enoor off',
      ],
      arabicPhrases: [
        'اطفي نور الاوضه',
        'اقفل نور الاوضه',
        'اطفي النور',
        'اقفل النور',
        'طفي النور',
        'نور اوف',
        'اطفي الاضاءه',
        'اقفل الاضاءه',
        'اطفي اللمبه',
        'اقفل اللمبه',
      ],
    ),
    _VoiceCommandRule(
      token: 'R2_ON',
      description: 'Relay 2 ON: Cooling Fan (Pin D8)',
      category: 'Relay',
      englishPhrases: [
        'turn on the fan',
        'turn on fan',
        'fan on',
        'turn fan on',
        'start fan',
        'switch on fan',
        'shaghal el marwaha',
        'shaghal elmarwaha',
        'sha8al el marwaha',
        'eftah el marwaha',
        'iftah el marwaha',
        'iftah elmarwaha',
        'shaghal el fan',
        'marwaha on',
        'el marwaha on',
      ],
      arabicPhrases: [
        'شغل المروحه',
        'افتح المروحه',
        'ولع المروحه',
        'شغل الفان',
        'مروحه اون',
      ],
    ),
    _VoiceCommandRule(
      token: 'R2_OFF',
      description: 'Relay 2 OFF: Cooling Fan (Pin D8)',
      category: 'Relay',
      englishPhrases: [
        'turn off the fan',
        'turn off fan',
        'fan off',
        'turn fan off',
        'stop fan',
        'switch off fan',
        'itfi el marwaha',
        'etfi el marwaha',
        'itfi elmarwaha',
        'etfi elmarwaha',
        'eqfel el marwaha',
        'ekfel el marwaha',
        'e2fel el marwaha',
        'waghaf el marwaha',
        'marwaha off',
        'el marwaha off',
      ],
      arabicPhrases: [
        'اطفي المروحه',
        'اقفل المروحه',
        'طفي المروحه',
        'وقف المروحه',
        'مروحه اوف',
      ],
    ),
    _VoiceCommandRule(
      token: 'R3_ON',
      description: 'Relay 3 ON: Smart Plug / TV (Pin D9)',
      category: 'Relay',
      englishPhrases: [
        'turn on the tv',
        'turn on tv',
        'tv on',
        'turn tv on',
        'plug on',
        'turn on plug',
        'turn on the plug',
        'switch on tv',
        'turn on socket',
        'shaghal el tv',
        'eftah el tv',
        'iftah el tv',
        'sha8al el tv',
        'shaghal el television',
        'eftah el television',
        'iftah el television',
        'shaghal el fesha',
        'eftah el fesha',
        'iftah el fesha',
        'shaghal el shasha',
        'eftah el shasha',
        'iftah el shasha',
      ],
      arabicPhrases: [
        'شغل التلفزيون',
        'افتح التلفزيون',
        'شغل التليفزيون',
        'افتح التليفزيون',
        'شغل الفيشه',
        'افتح الفيشه',
        'شغل الشاشه',
        'افتح الشاشه',
        'ولع التلفزيون',
      ],
    ),
    _VoiceCommandRule(
      token: 'R3_OFF',
      description: 'Relay 3 OFF: Smart Plug / TV (Pin D9)',
      category: 'Relay',
      englishPhrases: [
        'turn off the tv',
        'turn off tv',
        'tv off',
        'turn tv off',
        'plug off',
        'turn off plug',
        'turn off the plug',
        'switch off tv',
        'turn off socket',
        'itfi el tv',
        'etfi el tv',
        'eqfel el tv',
        'e2fel el tv',
        'ekfel el tv',
        'itfi el television',
        'etfi el television',
        'eqfel el television',
        'itfi el fesha',
        'etfi el fesha',
        'eqfel el fesha',
        'itfi el shasha',
        'etfi el shasha',
        'eqfel el shasha',
      ],
      arabicPhrases: [
        'اطفي التلفزيون',
        'اقفل التلفزيون',
        'اطفي التليفزيون',
        'اقفل التليفزيون',
        'اطفي الفيشه',
        'اقفل الفيشه',
        'اطفي الشاشه',
        'اقفل الشاشه',
        'طفي التلفزيون',
      ],
    ),
  ];

  // Exposes built-in voice rules to the UI Command Guide without duplicating phrase lists.
  static List<CommandGuideItem> get builtInGuideItems => _rules
      .map(
        (r) => CommandGuideItem(
          token: r.token,
          description: r.description,
          category: r.category,
          englishPhrases: r.englishPhrases,
          arabicPhrases: r.arabicPhrases,
        ),
      )
      .toList(growable: false);

  // Normalizes Arabic text by unifying alefs, tah marbuta, and removing tashkeel / diacritics.
  static String normalizeArabic(String text) {
    var normalized = text;
    normalized = normalized.replaceAll(RegExp(r'[أإآٱ]'), 'ا');
    normalized = normalized.replaceAll(RegExp(r'ة'), 'ه');
    normalized = normalized.replaceAll(RegExp(r'ى'), 'ي');
    normalized = normalized.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    normalized = normalized.replaceAll(RegExp(r'\u0640'), '');
    normalized = normalized.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized;
  }

  // Pre-processes input transcript by converting English to lowercase and normalizing Arabic.
  static String preprocessTranscript(String transcript) {
    var processed = transcript.toLowerCase();
    processed = normalizeArabic(processed);
    return processed;
  }

  // Parses spoken transcript into a matching CommandResult (checking user custom scenes first).
  static CommandResult? parse(
    String rawTranscript, {
    List<CustomScene> customScenes = const [],
  }) {
    if (rawTranscript.trim().isEmpty) return null;

    final sanitizedInput = preprocessTranscript(rawTranscript);

    // Priority 0: User-defined custom aliases and multi-device scenes.
    // Flatten across all scenes and sort globally longest-first so shorter
    // phrases in one scene never hijack longer phrases in another scene.
    final sceneCandidates =
        <({CustomScene scene, String phrase, String normalizedPhrase})>[];
    for (final scene in customScenes) {
      if (scene.tokens.isEmpty) continue;
      for (final phrase in scene.triggerPhrases) {
        final normalizedPhrase = preprocessTranscript(phrase);
        if (normalizedPhrase.isNotEmpty) {
          sceneCandidates.add((
            scene: scene,
            phrase: phrase,
            normalizedPhrase: normalizedPhrase,
          ));
        }
      }
    }
    sceneCandidates.sort(
      (a, b) => b.normalizedPhrase.length.compareTo(a.normalizedPhrase.length),
    );
    for (final entry in sceneCandidates) {
      if (sanitizedInput.contains(entry.normalizedPhrase)) {
        return CommandResult(
          token: entry.scene.tokens.first,
          tokens: List<String>.from(entry.scene.tokens),
          matchedPhrase: entry.phrase,
          description: entry.scene.name,
          category: 'Scene',
        );
      }
    }

    // Priority 1..3: Built-in Master -> RGB -> Relay rules.
    for (final rule in _rules) {
      for (final englishPhrase in rule.englishPhrases) {
        final target = englishPhrase.toLowerCase().trim();
        if (sanitizedInput.contains(target)) {
          return CommandResult(
            token: rule.token,
            tokens: [rule.token],
            matchedPhrase: englishPhrase,
            description: rule.description,
            category: rule.category,
          );
        }
      }

      for (final arabicPhrase in rule.arabicPhrases) {
        final target = normalizeArabic(arabicPhrase);
        if (sanitizedInput.contains(target)) {
          return CommandResult(
            token: rule.token,
            tokens: [rule.token],
            matchedPhrase: arabicPhrase,
            description: rule.description,
            category: rule.category,
          );
        }
      }
    }

    return null;
  }
}
