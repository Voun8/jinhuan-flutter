import 'dart:math' as math;

import 'package:flutter/animation.dart';

enum ChatSkinPart { bubble, title, badge, reply, frame }

enum ChatSkinLayer { box, before, after, label }

typedef ChatSkinEnvironment = ({
  bool dark,
  bool mine,
  bool reduced,
  double width,
});

// Quoted data URLs and function arguments may contain CSS separators.
List<String> splitSkinCss(String source, String separators) {
  final result = <String>[];
  var start = 0;
  var depth = 0;
  String? quote;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (c == '\x5c') {
      i++;
    } else if (quote != null) {
      if (quote == c) quote = null;
    } else if (c == '"' || c == "'") {
      quote = c;
    } else if (c == '(' || c == '[' || c == '{') {
      depth++;
    } else if (c == ')' || c == ']' || c == '}') {
      depth--;
    } else if (depth == 0 && separators.contains(c)) {
      final token = source.substring(start, i).trim();
      if (token.isNotEmpty) result.add(token);
      start = i + 1;
    }
  }
  final last = source.substring(start).trim();
  if (last.isNotEmpty) result.add(last);
  return result;
}

List<String> skinCssWords(String value) => splitSkinCss(value, ' \r\n\t');

final _lengthToken = RegExp(r'^[-+.\d]|^(?:calc|min|max|clamp)\(');

bool isSkinCssLength(String token) => _lengthToken.hasMatch(token);

String skinBackgroundPosition(Iterable<String> tokens) {
  final position = tokens
      .where(
        (token) =>
            isSkinCssLength(token) ||
            const {'top', 'right', 'bottom', 'left', 'center'}.contains(token),
      )
      .join(' ');
  return position.isEmpty ? '0 0' : position;
}

int skinCssFunctionEnd(String source, int open) {
  var depth = 1;
  String? quote;
  for (var i = open + 1; i < source.length; i++) {
    final c = source[i];
    if (c == '\x5c') {
      i++;
    } else if (quote != null) {
      if (c == quote) quote = null;
    } else if (c == '"' || c == "'") {
      quote = c;
    } else if (c == '(') {
      depth++;
    } else if (c == ')' && --depth == 0) {
      return i;
    }
  }
  return -1;
}

Iterable<(String, String)> _blocks(String source) sync* {
  var start = 0;
  var open = -1;
  var depth = 0;
  var parens = 0;
  String? quote;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (c == '\x5c') {
      i++;
    } else if (quote != null) {
      if (c == quote) quote = null;
    } else if (c == '"' || c == "'") {
      quote = c;
    } else if (c == '(') {
      parens++;
    } else if (c == ')') {
      parens--;
    } else if (parens == 0 && c == '{') {
      if (depth++ == 0) open = i;
    } else if (parens == 0 && c == '}' && depth > 0 && --depth == 0) {
      yield (
        source.substring(start, open).trim(),
        source.substring(open + 1, i),
      );
      start = i + 1;
    } else if (parens == 0 && depth == 0 && c == ';') {
      start = i + 1;
    }
  }
}

typedef _Declaration = ({String value, bool important});
typedef _Frame = ({double at, Map<String, String> values});

final _important = RegExp(r'\s*!important\s*$', caseSensitive: false);
final _theme = RegExp(r'''\[data-theme\s*=\s*["']?(light|dark)''');
final _width = RegExp(r'(min|max)-width:\s*(\d+(?:\.\d+)?)(px|em|rem)');
final _classes = RegExp(r'\.[\w-]+');
final _webOnlyState = RegExp(
  r'data-(?:bubble-live|bubble-motion|page-hidden)\s*=',
);
final _nestedElement = RegExp(r'^\)\s+\.[\w-]+');

void _assign(Map<String, _Declaration> into, String key, _Declaration value) {
  if (into[key]?.important == true && !value.important) return;
  into.remove(key);
  into[key] = value;
}

Map<String, _Declaration> _declarations(String source) {
  final declarations = <String, _Declaration>{};
  for (final token in splitSkinCss(source, ';')) {
    final colon = token.indexOf(':');
    if (colon < 1) continue;
    final value = token.substring(colon + 1).trim();
    _assign(declarations, token.substring(0, colon).trim(), (
      value: value.replaceFirst(_important, ''),
      important: _important.hasMatch(value),
    ));
  }
  return declarations;
}

class _Rule {
  const _Rule(this.layer, this.selector, this.media, this.properties);

  final ChatSkinLayer layer;
  final String selector;
  final List<String> media;
  final Map<String, _Declaration> properties;

  int get specificity =>
      _classes.allMatches(selector).length + (selector.contains('[') ? 1 : 0);

  bool matches(ChatSkinEnvironment environment) {
    final theme = _theme.firstMatch(selector)?[1];
    if (theme != null && (theme == 'dark') != environment.dark) return false;
    if (selector.contains('.mine') && !environment.mine) return false;
    for (final query in media) {
      if (query.contains('prefers-reduced-motion') &&
          query.contains(RegExp(r':\s*reduce\b')) != environment.reduced) {
        return false;
      }
      if (query.contains('prefers-color-scheme') &&
          query.contains('dark') != environment.dark) {
        return false;
      }
      for (final m in _width.allMatches(query)) {
        final limit = double.parse(m[2]!) * (m[3] == 'px' ? 1 : 16);
        if (m[1] == 'max'
            ? environment.width > limit
            : environment.width < limit) {
          return false;
        }
      }
    }
    return true;
  }
}

/// 站点全局浅色 / 深色基础 CSS 变量（与网页端 `style.css` 对齐），
/// 保证使用 `var(--surface)`、`var(--text)`、`var(--line)`、`var(--primary)` 等变量的皮肤在客户端正常求值。
const Map<String, String> _siteLightVariables = {
  '--bg': '#f7f6f0',
  '--surface': '#ffffff',
  '--surface-2': '#ebeee7',
  '--surface-3': '#e1e6dc',
  '--line': '#d9dfd5',
  '--text': '#172d25',
  '--text-2': '#4d5c53',
  '--text-3': '#647169',
  '--primary': '#1f6b4f',
  '--primary-ink': '#ffffff',
  '--primary-soft': '#e6eedb',
  '--brand-accent': '#b7ce78',
  '--like': '#e5484d',
  '--like-soft': '#fdeceb',
  '--gold': '#b7791f',
  '--gold-soft': '#fbf1df',
  '--accent': '#b7791f',
  '--accent-soft': '#fbf1df',
  '--ok': '#1f8a5b',
  '--err': '#d93a2b',
};

const Map<String, String> _siteDarkVariables = {
  '--bg': '#14261f',
  '--surface': '#1d3329',
  '--surface-2': '#273e32',
  '--surface-3': '#30493b',
  '--line': '#40564a',
  '--text': '#f7f6f0',
  '--text-2': '#b6c2b8',
  '--text-3': '#8a978d',
  '--primary': '#b7ce78',
  '--primary-ink': '#172d25',
  '--primary-soft': '#2b4433',
  '--brand-accent': '#b7ce78',
  '--like': '#ff6b6f',
  '--like-soft': '#3a2224',
  '--gold': '#e0a64a',
  '--gold-soft': '#33291a',
  '--accent': '#e0a64a',
  '--accent-soft': '#33291a',
  '--ok': '#1f8a5b',
  '--err': '#d93a2b',
};

final _rootThemeSelector = RegExp(
  r'''^(?::root|html)?\s*\[data-theme\s*=\s*["']?(light|dark)["']?\]\s*$''',
  caseSensitive: false,
);

class ChatSkinSheet {
  ChatSkinSheet._(
    this._rules,
    this._defaults,
    this._darkDefaults,
    this._lightDefaults,
    this._animations,
  );

  final List<_Rule> _rules;
  bool get hasRules => _rules.isNotEmpty;
  final Map<String, String> _defaults;
  final Map<String, String> _darkDefaults;
  final Map<String, String> _lightDefaults;
  final Map<String, List<_Frame>> _animations;
  final _cascades = <ChatSkinEnvironment, ChatSkinCascade>{};

  factory ChatSkinSheet.parse(
    String css,
    ChatSkinPart part,
    String id, {
    String? selector,
  }) {
    final target = RegExp(
      (selector == null
              ? '(?:\\.cskin-${part.name}-${RegExp.escape(id)}|:scope|\\.${part.name})'
              : RegExp.escape(selector)) +
          r'(?![\w-])',
    );
    final rules = <_Rule>[];
    final defaults = <String, String>{};
    final darkDefaults = <String, String>{};
    final lightDefaults = <String, String>{};
    final animations = <String, List<_Frame>>{};

    void collectRootVars(
      Map<String, String> bucket,
      Map<String, _Declaration> values,
    ) {
      for (final entry in values.entries) {
        if (entry.key.startsWith('--')) {
          bucket[entry.key] = entry.value.value;
        }
      }
    }

    void read(String source, List<String> media) {
      for (final (ruleSelector, body) in _blocks(source)) {
        if (ruleSelector.startsWith('@media')) {
          read(body, [...media, ruleSelector]);
        } else if (ruleSelector.startsWith('@layer') ||
            ruleSelector.startsWith('@supports') ||
            ruleSelector.startsWith('@container')) {
          read(body, media);
        } else if (ruleSelector.startsWith('@property ')) {
          final initial = _declarations(body)['initial-value']?.value;
          if (initial != null) {
            defaults[ruleSelector.substring(10).trim()] = initial;
          }
        } else if (ruleSelector.startsWith('@keyframes ')) {
          final frames = <_Frame>[];
          for (final (positions, declarations) in _blocks(body)) {
            final values = _declarations(declarations)
                .map((k, v) => MapEntry(k, v.value));
            for (final position in splitSkinCss(positions, ',')) {
              final ratio = switch (position) {
                'from' => 0.0,
                'to' => 1.0,
                _ =>
                  (double.tryParse(position.replaceFirst('%', '')) ?? 0) / 100,
              };
              frames.add((at: ratio, values: values));
            }
          }
          frames.sort((a, b) => a.at.compareTo(b.at));
          animations[ruleSelector.substring(11).trim()] = frames;
        } else if (!ruleSelector.startsWith('@')) {
          final values = _declarations(body);
          for (final s in splitSkinCss(ruleSelector, ',')) {
            final trimmed = s.trim();
            if (trimmed == ':root' || trimmed == 'html') {
              // 支持媒体查询内的根暗黑/浅色变量块（如 `@media (prefers-color-scheme: dark) { :root { ... } }`）。
              final prefersDark = media.any(
                (q) => q.contains('prefers-color-scheme') && q.contains('dark'),
              );
              final prefersLight = media.any(
                (q) =>
                    q.contains('prefers-color-scheme') && q.contains('light'),
              );
              collectRootVars(
                prefersDark
                    ? darkDefaults
                    : prefersLight
                    ? lightDefaults
                    : defaults,
                values,
              );
              continue;
            }
            final rootTheme = _rootThemeSelector.firstMatch(trimmed);
            if (rootTheme != null) {
              collectRootVars(
                rootTheme[1]!.toLowerCase() == 'dark'
                    ? darkDefaults
                    : lightDefaults,
                values,
              );
              continue;
            }
            final match = target.firstMatch(trimmed);
            if (match == null) continue;
            final tail = trimmed.substring(match.end);
            if (selector != null &&
                (_webOnlyState.hasMatch(trimmed) ||
                    _nestedElement.hasMatch(tail))) {
              continue;
            }
            final layer = RegExp(r'(?:\:|\:\:)before\s*$').hasMatch(tail)
                ? ChatSkinLayer.before
                : RegExp(r'(?:\:|\:\:)after\s*$').hasMatch(tail)
                ? ChatSkinLayer.after
                : tail.contains('.cskin-title-name')
                ? ChatSkinLayer.label
                : ChatSkinLayer.box;
            rules.add(_Rule(layer, trimmed, media, values));
          }
        }
      }
    }

    read(css.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), ''), const []);
    return ChatSkinSheet._(
      rules,
      defaults,
      darkDefaults,
      lightDefaults,
      animations,
    );
  }

  ChatSkinCascade cascade(ChatSkinEnvironment environment) =>
      _cascades.putIfAbsent(environment, () {
        final layers = <ChatSkinLayer, Map<String, _Declaration>>{};
        final rules =
            _rules.where((rule) => rule.matches(environment)).indexed.toList()
              ..sort((a, b) {
                final order = a.$2.specificity.compareTo(b.$2.specificity);
                return order == 0 ? a.$1.compareTo(b.$1) : order;
              });
        for (final (_, rule) in rules) {
          final declarations = layers.putIfAbsent(rule.layer, () => {});
          rule.properties.forEach(
            (key, value) => _assign(declarations, key, value),
          );
        }
        final resolvedDefaults = <String, String>{
          ...(environment.dark ? _siteDarkVariables : _siteLightVariables),
          ..._defaults,
          ...(environment.dark ? _darkDefaults : _lightDefaults),
        };
        return ChatSkinCascade._(layers, resolvedDefaults, _animations);
      });
}

class ChatSkinCascade {
  ChatSkinCascade._(
    this._layers,
    this._defaults,
    Map<String, List<_Frame>> animations,
  ) : _tracks = {
        for (final layer in _layers.entries)
          layer.key: _animationTracks(layer.value, animations, _defaults),
      };

  final Map<ChatSkinLayer, Map<String, _Declaration>> _layers;
  final Map<String, String> _defaults;
  final Map<ChatSkinLayer, List<_Track>> _tracks;

  bool get animated =>
      _tracks.values.expand((tracks) => tracks).any((track) => !track.paused);

  int get viewportVariants => _tracks.values
      .expand((tracks) => tracks)
      .fold(1, (count, track) => math.max(count, track.variantCount));

  Map<ChatSkinLayer, Map<String, String>> sample(
    double seconds, {
    Map<String, String> boxImportant = const {},
    int variant = 0,
  }) {
    final inherited = <String, String>{..._defaults};
    final result = <ChatSkinLayer, Map<String, String>>{};
    for (final layer in ChatSkinLayer.values) {
      final rules = _layers[layer] ?? const <String, _Declaration>{};
      final values = <String, String>{
        for (final entry in rules.entries)
          if (!entry.value.important) entry.key: entry.value.value,
      };
      void apply(String key, String value) {
        values.remove(key);
        values[key] = value;
      }

      for (final track in _tracks[layer] ?? const <_Track>[]) {
        track.at(seconds, variant).forEach(apply);
      }
      // The catalog's border rules precede the component stylesheet.
      if (layer == ChatSkinLayer.box) boxImportant.forEach(apply);
      for (final entry in rules.entries) {
        if (entry.value.important) apply(entry.key, entry.value.value);
      }
      final variables = layer == ChatSkinLayer.box ? inherited : {...inherited};
      variables.addAll({
        for (final e in values.entries)
          if (e.key.startsWith('--')) e.key: e.value,
      });
      final substitution = _Variables(variables);
      result[layer] = {
        for (final entry in values.entries)
          if (!entry.key.startsWith('--') && !entry.key.startsWith('animation'))
            entry.key: substitution.resolve(entry.value),
      };
    }
    return result;
  }
}

class _Variables {
  _Variables(this.values);
  final Map<String, String> values;
  final _resolved = <String, String>{};
  final _reading = <String>{};

  String resolve(String value) {
    final buffer = StringBuffer();
    var start = 0;
    while (true) {
      final index = value.indexOf('var(', start);
      if (index < 0) return (buffer..write(value.substring(start))).toString();
      final end = skinCssFunctionEnd(value, index + 3);
      if (end < 0) return value;
      final parts = splitSkinCss(value.substring(index + 4, end), ',');
      buffer.write(value.substring(start, index));
      if (parts.isNotEmpty) {
        final replacement = _lookup(parts.first);
        buffer.write(
          replacement ??
              (parts.length > 1 ? resolve(parts.skip(1).join(',')) : ''),
        );
      }
      start = end + 1;
    }
  }

  String? _lookup(String key) {
    final value = values[key];
    if (value == null || !_reading.add(key)) return null;
    final computed = _resolved[key] ??= resolve(value);
    _reading.remove(key);
    return computed;
  }
}

const _curves = {
  'linear': Curves.linear,
  'ease': Curves.ease,
  'ease-in': Curves.easeIn,
  'ease-out': Curves.easeOut,
  'ease-in-out': Curves.easeInOut,
};

List<_Track> _animationTracks(
  Map<String, _Declaration> declarations,
  Map<String, List<_Frame>> animations,
  Map<String, String> initialValues,
) {
  final shorthand = declarations['animation']?.value ?? '';
  final overrideName = declarations['animation-name']?.value;
  if (shorthand == 'none' || overrideName == 'none') return const [];
  return [
    for (final item in splitSkinCss(shorthand, ','))
      if (_track(item, declarations, animations, overrideName, initialValues)
          case final _Track track)
        track,
  ];
}

// A missing starting keyframe animates from the computed style. Sprite sheets
// often specify that position in the background shorthand, not a longhand.
String _baseBackgroundPosition(Map<String, _Declaration> declarations) {
  for (final entry in declarations.entries.toList().reversed) {
    if (entry.key == 'background-position') return entry.value.value;
    if (entry.key == 'background') {
      return splitSkinCss(entry.value.value, ',')
          .map(
            (layer) => skinBackgroundPosition(
              skinCssWords(splitSkinCss(layer, '/').first),
            ),
          )
          .join(', ');
    }
  }
  return '0 0';
}

_Track? _track(
  String item,
  Map<String, _Declaration> declarations,
  Map<String, List<_Frame>> animations,
  String? overrideName,
  Map<String, String> initialValues,
) {
  final words = skinCssWords(item);
  final name = overrideName ?? words.where(animations.containsKey).firstOrNull;
  var frames = animations[name];
  final times = words.map(_seconds).whereType<double>().toList();
  if (frames == null || frames.isEmpty || times.isEmpty || times.first <= 0) {
    return null;
  }
  if (frames.first.at > 0) {
    final initial = {
      for (final entry in frames.first.values.entries)
        if ((entry.key == 'background-position'
                ? _baseBackgroundPosition(declarations)
                : declarations[entry.key]?.value ??
                      initialValues[entry.key] ??
                      (entry.key == 'transform' &&
                              entry.value.startsWith('rotate(')
                          ? 'rotate(0deg)'
                          : null))
            case final String value)
          entry.key: value,
    };
    if (initial.isNotEmpty) frames = [(at: 0.0, values: initial), ...frames];
  }
  final timing =
      declarations['animation-timing-function']?.value ??
      words
          .where(
            (word) =>
                word.startsWith('step') ||
                word.startsWith('cubic-bezier(') ||
                _curves.containsKey(word),
          )
          .firstOrNull ??
      'ease';
  final delay = declarations['animation-delay']?.value ?? '';
  final paused =
      (declarations['animation-play-state']?.value ??
          (words.contains('paused') ? 'paused' : 'running')) ==
      'paused';
  return _Track(
    frames,
    times.first,
    _seconds(delay) ?? times.elementAtOrNull(1) ?? 0,
    timing,
    words,
    paused,
    paused ? _randomDelay(delay) : null,
  );
}

({double first, double step, int count})? _randomDelay(String value) {
  if (!value.startsWith('random(') || !value.endsWith(')')) return null;
  final parts = splitSkinCss(value.substring(7, value.length - 1), ',');
  if (parts.length != 3) return null;
  final [first, last, step] = parts.map(_seconds).toList();
  if (first == null ||
      last == null ||
      step == null ||
      !first.isFinite ||
      !last.isFinite ||
      !step.isFinite ||
      last < first ||
      step <= 0) {
    return null;
  }
  return (
    first: first,
    step: step,
    count: ((last - first) / step).clamp(0, 255).floor() + 1,
  );
}

double? _seconds(String word) {
  if (word.endsWith('ms')) {
    final ms = double.tryParse(word.substring(0, word.length - 2));
    return ms == null ? null : ms / 1000;
  }
  return word.endsWith('s')
      ? double.tryParse(word.substring(0, word.length - 1))
      : null;
}

class _Track {
  const _Track(
    this.frames,
    this.duration,
    this.delay,
    this.timing,
    this.options,
    this.paused,
    this.randomDelay,
  );
  final List<_Frame> frames;
  final double duration;
  final double delay;
  final String timing;
  final List<String> options;
  final bool paused;
  final ({double first, double step, int count})? randomDelay;

  int get variantCount => randomDelay?.count ?? 1;

  Map<String, String> at(double time, int variant) {
    final range = randomDelay;
    final offset = range == null
        ? delay
        : range.first + (range.count - 1 - variant % range.count) * range.step;
    if (paused) time = 0;
    if (time < offset) return const {};
    final cycles = math.max(0.0, (time - offset) / duration);
    var progress = options.contains('infinite')
        ? cycles % 1
        : math.min(cycles, 1.0);
    final alternate =
        options.contains('alternate') || options.contains('alternate-reverse');
    final reversed =
        options.contains('reverse') || options.contains('alternate-reverse');
    if (reversed != (alternate && cycles.floor().isOdd)) {
      progress = 1 - progress;
    }
    final end = frames.indexWhere((frame) => frame.at > progress);
    if (end == -1) return frames.last.values;
    if (end == 0) return frames.first.values;
    final start = frames[end - 1];
    final next = frames[end];
    var ratio = (progress - start.at) / (next.at - start.at);
    if (timing.startsWith('step')) {
      final size =
          int.tryParse(RegExp(r'\d+').firstMatch(timing)?[0] ?? '') ?? 1;
      ratio = timing.contains('start')
          ? (ratio * size).ceil() / size
          : (ratio * size).floor() / size;
    } else {
      final bezier = _number
          .allMatches(timing)
          .map((m) => double.parse(m[0]!))
          .toList();
      final curve = bezier.length == 4
          ? Cubic(bezier[0], bezier[1], bezier[2], bezier[3])
          : _curves[timing];
      ratio = (curve ?? Curves.linear).transform(ratio.clamp(0, 1));
    }
    return {
      for (final entry in start.values.entries)
        entry.key: _lerp(entry.key, entry.value, next.values[entry.key], ratio),
    };
  }
}

final _number = RegExp(r'-?(?:\d+(?:\.\d*)?|\.\d+)');
final _numericVariable = RegExp(
  r'^-?(?:\d+(?:\.\d*)?|\.\d+)(?:%|deg|px|em|rem)?$',
);
final _animatedDimension = RegExp(
  r'(?<![\w-])(-?(?:\d+(?:\.\d*)?|\.\d+))(%|[a-z]+)?',
);
const _numericTracks = {
  'transform',
  'background-position',
  'background-size',
  'opacity',
  'clip-path',
};

String _expandInset(String value) {
  if (!value.startsWith('inset(') || value.contains(' round ')) return value;
  final sides = skinCssWords(value.substring(6, value.length - 1));
  final top = sides.firstOrNull;
  if (top == null) return value;
  final right = sides.elementAtOrNull(1) ?? top;
  final bottom = sides.elementAtOrNull(2) ?? top;
  final left = sides.elementAtOrNull(3) ?? right;
  return 'inset($top $right $bottom $left)';
}

String _lerp(String key, String from, String? to, double progress) {
  if (to == null || from == to || progress <= 0) return from;
  if (_numericTracks.contains(key) ||
      (key.startsWith('--') && _numericVariable.hasMatch(from))) {
    final startValue = key == 'clip-path' ? _expandInset(from) : from;
    final endValue = key == 'clip-path' ? _expandInset(to) : to;
    final a = _animatedDimension.allMatches(startValue).toList();
    final b = _animatedDimension.allMatches(endValue).toList();
    if (a.length == b.length &&
        startValue.replaceAll(_animatedDimension, '0') ==
            endValue.replaceAll(_animatedDimension, '0')) {
      final values = <String>[];
      for (final (index, term) in a.indexed) {
        final start = double.parse(term[1]!);
        final end = double.parse(b[index][1]!);
        final unit = term[2] ?? '';
        final nextUnit = b[index][2] ?? '';
        if (unit != nextUnit && start != 0 && end != 0) {
          if ({unit, nextUnit}.containsAll({'px', '%'})) {
            values.add(
              'calc(${start * (1 - progress)}$unit + ${end * progress}$nextUnit)',
            );
            continue;
          }
          return progress < .5 ? from : to;
        }
        final value = (start + (end - start) * progress).toStringAsFixed(5);
        values.add('$value${start == 0 ? nextUnit : unit}');
      }
      var index = 0;
      return startValue.replaceAllMapped(
        _animatedDimension,
        (_) => values[index++],
      );
    }
  }
  return progress < .5 ? from : to;
}
