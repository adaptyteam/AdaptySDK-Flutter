// The package compiles for the web, where an int is a JavaScript number: an integer literal past 2^53 is a compile
// error in dart2js, and it breaks the build of every app with a web target, even when no web code calls the SDK. No
// gate compiles for the web, so this test reads the sources under lib/ for such literals, outside comments and strings.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The largest magnitude a web int holds exactly.
final BigInt _limit = BigInt.one << 53;

/// [source] with its comments and the text of its strings replaced by spaces; code inside `${...}` stays.
String _code(String source) {
  final out = StringBuffer();
  // The open strings: the quote text of each, whether it is raw, and the brace depth of an open interpolation.
  final strings = <({String quote, bool raw, int depth})>[];
  var i = 0;
  bool at(String text) => source.startsWith(text, i);
  while (i < source.length) {
    final top = strings.isEmpty ? null : strings.last;
    if (top == null || top.depth > 0) {
      // Code, either at the top or inside an interpolation.
      if (at('//')) {
        while (i < source.length && source[i] != '\n') {
          out.write(' ');
          i++;
        }
      } else if (at('/*')) {
        var depth = 0;
        do {
          if (at('/*')) {
            depth++;
            out.write('  ');
            i += 2;
          } else if (at('*/')) {
            depth--;
            out.write('  ');
            i += 2;
          } else {
            out.write(source[i] == '\n' ? '\n' : ' ');
            i++;
          }
        } while (depth > 0 && i < source.length);
      } else if (RegExp(r'''(?:(?<![\w$])r)?("""|'\'\'|"|')''').matchAsPrefix(source, i) case final open?) {
        final text = open.group(0)!;
        final raw = text.startsWith('r');
        strings.add((quote: raw ? text.substring(1) : text, raw: raw, depth: 0));
        out.write(' ' * text.length);
        i += text.length;
      } else {
        if (top != null) {
          if (source[i] == '{') strings[strings.length - 1] = (quote: top.quote, raw: top.raw, depth: top.depth + 1);
          if (source[i] == '}') strings[strings.length - 1] = (quote: top.quote, raw: top.raw, depth: top.depth - 1);
        }
        out.write(source[i]);
        i++;
      }
    } else if (at(top.quote)) {
      strings.removeLast();
      out.write(' ' * top.quote.length);
      i += top.quote.length;
    } else if (!top.raw && at(r'\')) {
      out.write(source[i + 1] == '\n' ? ' \n' : '  ');
      i += 2;
    } else if (!top.raw && at(r'${')) {
      strings[strings.length - 1] = (quote: top.quote, raw: false, depth: 1);
      out.write('  ');
      i += 2;
    } else {
      out.write(source[i] == '\n' ? '\n' : ' ');
      i++;
    }
  }
  return out.toString();
}

/// The integer literals of [source] that a web int can't hold exactly, as written. Doubles are fine.
List<String> _unsafeLiterals(String source) => [
  for (final match in RegExp(
    r'(?<![\w.$])(0[xX][0-9a-fA-F][0-9a-fA-F_]*|\d[\d_]*)(?!\w|\.\d|[eE][+-]?\d)',
  ).allMatches(_code(source)))
    if (BigInt.parse(match.group(1)!.replaceAll('_', '').replaceFirst('0X', '0x')) > _limit) match.group(1)!,
];

void main() {
  group('the scan for integer literals a web int can\'t hold', () {
    test('finds a decimal literal past 2^53', () {
      expect(_unsafeLiterals('const _maxInt = 9223372036854775807;'), ['9223372036854775807']);
    });

    test('finds a hex literal past 2^53 and a negative one', () {
      expect(_unsafeLiterals('final a = 0xFFFFFFFFFFFFFFFF; final b = -9007199254740993;'), [
        '0xFFFFFFFFFFFFFFFF',
        '9007199254740993',
      ]);
    });

    test('finds a literal with digit separators', () {
      expect(_unsafeLiterals('final a = 9_223_372_036_854_775_807; final b = 0x7FFF_FFFF_FFFF_FFFF;'), [
        '9_223_372_036_854_775_807',
        '0x7FFF_FFFF_FFFF_FFFF',
      ]);
    });

    test('keeps 2^53 and what is below it', () {
      expect(_unsafeLiterals('final a = 9007199254740992; final b = 0x1FFFFFFFFFFFFF; final c = 2147483647;'), isEmpty);
    });

    test('lets doubles pass, long or in exponent form', () {
      expect(
        _unsafeLiterals('const a = 9223372036854775808.0; const b = 1e300; const c = 12345678901234567890.5;'),
        isEmpty,
      );
    });

    test('ignores comments and the text of strings, and reads the code inside an interpolation', () {
      expect(
        _unsafeLiterals(
          "// 9223372036854775807\n/* 9223372036854775807 /* nested */ 9223372036854775807 */\n"
          "final a = 'max is 9223372036854775807 or \\' 9223372036854775807';\n"
          "final b = r'9223372036854775807';\n"
          "final c = '''\n9223372036854775807\n''';\n"
          "final d = 'x \${9223372036854775807} y';\n",
        ),
        ['9223372036854775807'],
      );
    });
  });

  test('no source under lib/ has an integer literal a web int can\'t hold', () {
    final found = {
      for (final entity in Directory('lib').listSync(recursive: true))
        if (entity is File && entity.path.endsWith('.dart'))
          if (_unsafeLiterals(entity.readAsStringSync()) case final literals when literals.isNotEmpty)
            entity.path: literals,
    };

    expect(found, isEmpty, reason: 'write it as a double, or build it from parts that fit in 2^53');
  });
}
