import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as image;
import 'package:nepali_utils/nepali_utils.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class BillOcrLine {
  const BillOcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;
}

class BillOcrResult {
  const BillOcrResult({
    this.billNumber,
    this.panNumber,
    this.billDateAd,
    this.totalAmount,
  });

  static const detectableFieldCount = 4;

  final String? billNumber;
  final String? panNumber;
  final String? billDateAd;
  final String? totalAmount;

  int get detectedFieldCount => [billNumber, panNumber, billDateAd, totalAmount]
      .where((value) => value != null)
      .length;
}

class BillOcrException implements Exception {
  const BillOcrException();

  @override
  String toString() => 'The bill image could not be read.';
}

class BillImagePreprocessor {
  const BillImagePreprocessor();

  Future<String?> createEnhancedCopy(String imagePath) async {
    File? enhancedFile;
    try {
      final temporaryDirectory = await getTemporaryDirectory();
      final fileName = [
        'kar_upahar_ocr',
        DateTime.now().microsecondsSinceEpoch.toString(),
      ].join('_');
      enhancedFile = File(
        path.join(temporaryDirectory.path, '$fileName.jpg'),
      );
      final command = image.Command()
        ..decodeImageFile(imagePath)
        ..bakeOrientation()
        ..grayscale()
        ..adjustColor(contrast: 1.35)
        ..convolution(
          filter: const [0, -1, 0, -1, 5, -1, 0, -1, 0],
          amount: 0.55,
        )
        ..writeToFile(enhancedFile.path);
      await command.executeThread();
      return await enhancedFile.exists() ? enhancedFile.path : null;
    } catch (_) {
      if (enhancedFile != null && await enhancedFile.exists()) {
        await enhancedFile.delete();
      }
      return null;
    }
  }
}

class BillOcrService {
  const BillOcrService({
    this.preprocessor = const BillImagePreprocessor(),
  });

  final BillImagePreprocessor preprocessor;

  Future<BillOcrResult> scan(String imagePath) async {
    try {
      final parser = BillOcrParser();
      final lines = await _recognize(imagePath);
      final firstResult = parser.parse(lines);
      if (firstResult.detectedFieldCount ==
          BillOcrResult.detectableFieldCount) {
        return firstResult;
      }

      String? enhancedPath;
      try {
        enhancedPath = await preprocessor.createEnhancedCopy(imagePath);
        if (enhancedPath == null) return firstResult;
        lines.addAll(await _recognize(enhancedPath));
        return parser.parse(lines);
      } catch (_) {
        return firstResult;
      } finally {
        if (enhancedPath != null) {
          final enhancedFile = File(enhancedPath);
          if (await enhancedFile.exists()) await enhancedFile.delete();
        }
      }
    } catch (_) {
      // Do not expose or log recognized bill text.
      throw const BillOcrException();
    }
  }

  Future<List<BillOcrLine>> _recognize(String imagePath) async {
    final input = InputImage.fromFilePath(imagePath);
    final lines = <BillOcrLine>[];
    for (final script in [
      TextRecognitionScript.latin,
      TextRecognitionScript.devanagiri,
    ]) {
      final recognizer = TextRecognizer(script: script);
      try {
        final text = await recognizer.processImage(input);
        for (final block in text.blocks) {
          for (final line in block.lines) {
            final box = line.boundingBox;
            lines.add(BillOcrLine(
              text: line.text,
              left: box.left,
              top: box.top,
              width: box.width,
              height: box.height,
            ));
          }
        }
      } finally {
        await recognizer.close();
      }
    }
    return lines;
  }
}

class BillOcrParser {
  const BillOcrParser();

  BillOcrResult parse(
    List<BillOcrLine> source, {
    DateTime? now,
  }) {
    final lines = _prepareLines(source);
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);
    final pageBottom = lines.fold<double>(
      1,
      (bottom, line) =>
          line.top + line.height > bottom ? line.top + line.height : bottom,
    );

    return BillOcrResult(
      billNumber: _findBillNumber(lines),
      panNumber: _findPan(lines, pageBottom),
      billDateAd: _findDate(lines, today, pageBottom),
      totalAmount: _findAmount(lines, pageBottom),
    );
  }

  static String normalizeOcrDigits(String value) {
    const digitReplacements = {
      '०': '0',
      '१': '1',
      '२': '2',
      '३': '3',
      '४': '4',
      '५': '5',
      '६': '6',
      '७': '7',
      '८': '8',
      '९': '9',
    };
    var normalized = value;
    for (final replacement in digitReplacements.entries) {
      normalized = normalized.replaceAll(
        replacement.key,
        replacement.value,
      );
    }
    return normalized
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('−', '-')
        .replaceAll('‐', '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  List<BillOcrLine> _prepareLines(List<BillOcrLine> source) {
    final sorted = source
        .map(
          (line) => BillOcrLine(
            text: normalizeOcrDigits(line.text),
            left: line.left,
            top: line.top,
            width: line.width,
            height: line.height,
          ),
        )
        .where((line) => line.text.isNotEmpty)
        .toList()
      ..sort((a, b) {
        final rowTolerance = ((a.height + b.height) / 2) * 0.45;
        if ((a.top - b.top).abs() <= rowTolerance) {
          return a.left.compareTo(b.left);
        }
        return a.top.compareTo(b.top);
      });

    final unique = <BillOcrLine>[];
    for (final line in sorted) {
      final canonical = line.text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      final duplicate = unique.any((other) {
        final otherCanonical =
            other.text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        final rowTolerance =
            (line.height > other.height ? line.height : other.height) * 0.7;
        return canonical == otherCanonical &&
            (line.top - other.top).abs() <= rowTolerance;
      });
      if (!duplicate) unique.add(line);
    }
    return unique;
  }

  String? _findBillNumber(List<BillOcrLine> lines) {
    final candidates = <_Candidate<String>>[];
    final label = RegExp(
      r'(?:(?:tax\s*)?(?:bill|invoice|lnvoice)\s*(?:(?:serial\s*)?(?:n[o0]\.?|number)|#)|(?:(?:कर\s*)?(?:बिल|बीजक)|(?:इनभ्वाइस|इन्भोइस|इन्वाइस))\s*(?:नं\.?|नम्बर|नंबर|क्रमाङ्क|क्रमांक|#))',
      caseSensitive: false,
      unicode: true,
    );

    for (var i = 0; i < lines.length; i++) {
      final text = lines[i].text;
      for (final match in label.allMatches(text)) {
        final afterLabel = _billNumberFromText(text.substring(match.end));
        if (afterLabel != null) {
          candidates.add(_Candidate(afterLabel, 140));
        }

        final beforeLabel = _lastBillNumberFromText(
          text.substring(0, match.start),
        );
        if (beforeLabel != null) {
          candidates.add(_Candidate(beforeLabel, 115));
        }

        for (var offset = 1;
            offset <= 3 && i + offset < lines.length;
            offset++) {
          final possibleValueLine = lines[i + offset];
          if (label.hasMatch(possibleValueLine.text) ||
              !_isAdjacentBillNumberLine(lines[i], possibleValueLine)) {
            continue;
          }
          final adjacentValue = _billNumberFromText(
            possibleValueLine.text,
            allowLettersOnly: false,
          );
          if (adjacentValue == null) continue;
          final sameRow = (possibleValueLine.top - lines[i].top).abs() <=
              _larger(lines[i].height, possibleValueLine.height) * 0.8;
          candidates.add(
            _Candidate(adjacentValue, sameRow ? 105 - offset : 90 - offset),
          );
          break;
        }
      }
    }

    return _confidentBest(candidates, minimumScore: 75);
  }

  String? _billNumberFromText(
    String source, {
    bool allowLettersOnly = true,
  }) {
    final withoutDelimiter = source.replaceFirst(
      RegExp(r'^\s*[:#=\-–—]*\s*'),
      '',
    );
    final tokenPattern = RegExp(
      r'[A-Za-z0-9\u0900-\u097F][A-Za-z0-9\u0900-\u097F._/\-]{0,31}',
      unicode: true,
    );
    for (final match in tokenPattern.allMatches(withoutDelimiter)) {
      final candidate = _cleanBillNumber(match.group(0)!);
      if (_isPlausibleBillNumber(
        candidate,
        allowLettersOnly: allowLettersOnly,
      )) {
        return candidate;
      }
    }
    return null;
  }

  String? _lastBillNumberFromText(String source) {
    final tokenPattern = RegExp(
      r'[A-Za-z0-9\u0900-\u097F][A-Za-z0-9\u0900-\u097F._/\-]{0,31}',
      unicode: true,
    );
    final matches = tokenPattern.allMatches(source).toList().reversed;
    for (final match in matches) {
      final candidate = _cleanBillNumber(match.group(0)!);
      if (_isPlausibleBillNumber(candidate, allowLettersOnly: true)) {
        return candidate;
      }
    }
    return null;
  }

  String _cleanBillNumber(String value) {
    return value.replaceAll(RegExp(r'^[._/\-]+|[._/\-]+$'), '');
  }

  bool _isPlausibleBillNumber(
    String value, {
    required bool allowLettersOnly,
  }) {
    if (value.isEmpty || value.length > 32) {
      return false;
    }
    final hasDigit = RegExp(r'[0-9]').hasMatch(value);
    if (!hasDigit && !allowLettersOnly) return false;
    const reservedWords = {
      'amount',
      'bill',
      'customer',
      'date',
      'invoice',
      'no',
      'number',
      'npr',
      'pan',
      'rs',
      'seller',
      'tax',
      'total',
      'vat',
      'बिल',
      'बीजक',
      'मिति',
      'नं',
      'नम्बर',
      'नंबर',
      'प्यान',
      'जम्मा',
    };
    if (reservedWords.contains(value.toLowerCase())) return false;
    if (RegExp(r'^\d{1,4}[-/.]\d{1,2}[-/.]\d{2,4}$').hasMatch(value)) {
      return false;
    }
    return true;
  }

  bool _isAdjacentBillNumberLine(
    BillOcrLine labelLine,
    BillOcrLine possibleValueLine,
  ) {
    final maximumHeight = _larger(labelLine.height, possibleValueLine.height);
    final sameRow =
        (possibleValueLine.top - labelLine.top).abs() <= maximumHeight * 0.8;
    final below = possibleValueLine.top >= labelLine.top &&
        possibleValueLine.top - (labelLine.top + labelLine.height) <=
            maximumHeight * 1.5;
    return sameRow || below;
  }

  double _larger(double first, double second) {
    return first > second ? first : second;
  }

  String? _findPan(List<BillOcrLine> lines, double pageBottom) {
    final candidates = <_Candidate<String>>[];
    final pattern = RegExp(
      r'(?<![A-Za-z0-9])([0-9OQIl|SZB][0-9OQIl|SZB\s-]{7,14})(?![A-Za-z0-9])',
      caseSensitive: false,
    );
    final label = RegExp(
      r'pan|vat|pan\s*[/\\-]\s*vat|प्यान|भ्याट|स्थायी\s*लेखा',
      caseSensitive: false,
    );
    final wrongOwner = RegExp(
      r'customer|buyer|purchaser|mobile|phone|telephone|ग्राहक|खरिदकर्ता|फोन|मोबाइल',
      caseSensitive: false,
    );

    for (var i = 0; i < lines.length; i++) {
      final text = lines[i].text;
      final context = _context(lines, i, before: 2, after: 1);
      final sameLine = label.hasMatch(text);
      final nearbyLabel = label.hasMatch(context);
      for (final match in pattern.allMatches(text)) {
        final rawValue = match.group(1)!;
        final value = _onlyDigits(rawValue);
        if (value.length != 9) continue;
        final originalDigitCount = RegExp(r'[0-9]').allMatches(rawValue).length;
        if (!sameLine && !nearbyLabel && originalDigitCount != 9) continue;

        var score = sameLine ? 120 : (nearbyLabel ? 75 : 15);
        if (RegExp(r'seller|vendor|supplier|बिक्रेता', caseSensitive: false)
            .hasMatch(text)) {
          score += 20;
        }
        if (wrongOwner.hasMatch(text)) score -= 100;
        score += _topPositionBonus(lines[i], pageBottom, maximum: 15);
        candidates.add(_Candidate(value, score));
      }
    }
    return _confidentBest(candidates, minimumScore: 15);
  }

  String? _findDate(
    List<BillOcrLine> lines,
    DateTime today,
    double pageBottom,
  ) {
    final candidates = <_Candidate<String>>[];
    final pattern = RegExp(
      r'(?<![A-Za-z0-9])([0-9OQIl|SZB]{1,4})\s*[-/.]\s*([0-9OQIl|SZB]{1,2})\s*[-/.]\s*([0-9OQIl|SZB]{2,4})(?![A-Za-z0-9])',
      caseSensitive: false,
    );
    final dayMonthNamePattern = RegExp(
      r'(?<![A-Za-z0-9])([0-9OQIl|SZB]{1,2})\s*[- ]\s*(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s*[-, ]+\s*([0-9OQIl|SZB]{2,4})(?![A-Za-z0-9])',
      caseSensitive: false,
    );
    final monthNameDayPattern = RegExp(
      r'(?<![A-Za-z0-9])(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+([0-9OQIl|SZB]{1,2})(?:st|nd|rd|th)?\s*,?\s*([0-9OQIl|SZB]{2,4})(?![A-Za-z0-9])',
      caseSensitive: false,
    );
    final label = RegExp(
      r'bill\s*date|invoice\s*date|transaction\s*date|date|बिल\s*मिति|मिति',
      caseSensitive: false,
    );
    final primaryLabel = RegExp(
      r'bill\s*date|invoice\s*date|transaction\s*date|बिल\s*मिति',
      caseSensitive: false,
    );
    final excludedLabel = RegExp(
      r'due\s*date|expiry|expiration|valid\s*(?:until|till)|delivery\s*date|म्याद',
      caseSensitive: false,
    );

    for (var i = 0; i < lines.length; i++) {
      final text = lines[i].text;
      final context = _context(lines, i, before: 2, after: 1);
      final sameLine = label.hasMatch(text);
      final nearbyLabel = label.hasMatch(context);
      final primary = primaryLabel.hasMatch(text);
      final excluded = excludedLabel.hasMatch(text);

      for (final match in pattern.allMatches(text)) {
        final date = _parseDateParts(
          _onlyDigits(match.group(1)!),
          _onlyDigits(match.group(2)!),
          _onlyDigits(match.group(3)!),
          today,
        );
        if (date == null) continue;
        final score = _dateScore(
          line: lines[i],
          pageBottom: pageBottom,
          sameLine: sameLine,
          nearbyLabel: nearbyLabel,
          primary: primary,
          excluded: excluded,
        );
        candidates.add(_Candidate(_isoDate(date), score));
      }

      for (final match in dayMonthNamePattern.allMatches(text)) {
        final month = _monthNumber(match.group(2)!);
        final date = month == null
            ? null
            : _parseDateParts(
                _onlyDigits(match.group(1)!),
                month.toString(),
                _onlyDigits(match.group(3)!),
                today,
              );
        if (date == null) continue;
        candidates.add(_Candidate(
          _isoDate(date),
          _dateScore(
            line: lines[i],
            pageBottom: pageBottom,
            sameLine: sameLine,
            nearbyLabel: nearbyLabel,
            primary: primary,
            excluded: excluded,
          ),
        ));
      }

      for (final match in monthNameDayPattern.allMatches(text)) {
        final month = _monthNumber(match.group(1)!);
        final date = month == null
            ? null
            : _parseDateParts(
                _onlyDigits(match.group(2)!),
                month.toString(),
                _onlyDigits(match.group(3)!),
                today,
              );
        if (date == null) continue;
        candidates.add(_Candidate(
          _isoDate(date),
          _dateScore(
            line: lines[i],
            pageBottom: pageBottom,
            sameLine: sameLine,
            nearbyLabel: nearbyLabel,
            primary: primary,
            excluded: excluded,
          ),
        ));
      }
    }
    return _confidentBest(candidates, minimumScore: 15);
  }

  int _dateScore({
    required BillOcrLine line,
    required double pageBottom,
    required bool sameLine,
    required bool nearbyLabel,
    required bool primary,
    required bool excluded,
  }) {
    var score = sameLine ? 110 : (nearbyLabel ? 70 : 15);
    if (primary) score += 25;
    if (excluded) score -= 120;
    score += _topPositionBonus(line, pageBottom, maximum: 12);
    return score;
  }

  int? _monthNumber(String value) {
    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final key = value.toLowerCase().substring(0, 3);
    return months[key];
  }

  DateTime? _parseDateParts(
    String first,
    String second,
    String third,
    DateTime today,
  ) {
    final a = int.tryParse(first);
    final b = int.tryParse(second);
    final c = int.tryParse(third);
    if (a == null || b == null || c == null) return null;

    final yearFirst = first.length == 4;
    var year = yearFirst ? a : c;
    final month = b;
    final day = yearFirst ? c : a;
    if (year < 100) year += 2000;

    DateTime converted;
    try {
      if (year >= 2070 && year <= 2100) {
        converted = NepaliDateTime(year, month, day).toDateTime();
      } else {
        if (year < 2000 || year > 2099) return null;
        converted = DateTime(year, month, day);
        if (converted.year != year ||
            converted.month != month ||
            converted.day != day) {
          return null;
        }
      }
    } catch (_) {
      return null;
    }

    final date = DateTime(converted.year, converted.month, converted.day);
    if (date.isAfter(today)) return null;
    return date;
  }

  String? _findAmount(List<BillOcrLine> lines, double pageBottom) {
    final candidates = <_Candidate<double>>[];
    final amountPattern = RegExp(
      r'(?<![A-Za-z0-9])([0-9OQIl|SZB]+(?:[,\s][0-9OQIl|SZB]{3})*(?:\.[0-9OQIl|SZB]{1,2})?)(?![A-Za-z0-9])',
      caseSensitive: false,
    );
    final strongTotalLabel = RegExp(
      r'grand\s*total|net\s*total|total\s*amount|amount\s*(?:payable|due)|balance\s*due|total\s+(?:incl(?:uding)?|after)\s+(?:vat|tax)|कुल\s*जम्मा|खुद\s*जम्मा|तिर्नुपर्ने|जम्मा.*कर\s*सहित',
      caseSensitive: false,
    );
    final totalLabel = RegExp(
      r'(?:^|\s)total(?:\s|:|$)|payable|जम्मा|कुल',
      caseSensitive: false,
    );
    final excludedLabel = RegExp(
      r'sub\s*total|subtotal|vat\s*(?:amount)?|tax\s*(?:amount)?|discount|tender|change|round(?:ing)?|छुट|कर\s*रकम',
      caseSensitive: false,
    );
    final currencyLabel = RegExp(
      r'(?:^|\s)(?:rs\.?|npr|रु\.?)(?:\s|$)',
      caseSensitive: false,
    );

    for (var i = 0; i < lines.length; i++) {
      final sameLine = lines[i].text;
      final context = _context(lines, i, before: 2, after: 1);
      final hasStrongTotal = strongTotalLabel.hasMatch(sameLine);
      final hasTotal = hasStrongTotal || totalLabel.hasMatch(sameLine);
      final nearbyTotal = totalLabel.hasMatch(context);
      if (!hasTotal && !nearbyTotal) continue;

      for (final match in amountPattern.allMatches(sameLine)) {
        final normalizedAmount = _repairDigitConfusions(match.group(1)!)
            .replaceAll(RegExp(r'[,\s]'), '');
        final value = double.tryParse(normalizedAmount);
        if (value == null || value <= 100) continue;
        var score = hasStrongTotal ? 135 : (hasTotal ? 105 : 70);
        if (excludedLabel.hasMatch(sameLine) && !hasStrongTotal) {
          score -= 120;
        }
        if (currencyLabel.hasMatch(sameLine) ||
            currencyLabel.hasMatch(context)) {
          score += 12;
        }
        score += ((match.start / (sameLine.length + 1)) * 30).round();
        score += _bottomPositionBonus(lines[i], pageBottom, maximum: 20);
        candidates.add(_Candidate(value, score));
      }
    }

    final value = _confidentBest(candidates, minimumScore: 60);
    if (value == null) return null;
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2);
  }

  String _context(
    List<BillOcrLine> lines,
    int index, {
    required int before,
    required int after,
  }) {
    final start = index - before < 0 ? 0 : index - before;
    final end =
        index + after + 1 > lines.length ? lines.length : index + after + 1;
    return lines.sublist(start, end).map((line) => line.text).join(' ');
  }

  String _repairDigitConfusions(String value) {
    const replacements = {
      'O': '0',
      'Q': '0',
      'I': '1',
      'L': '1',
      '|': '1',
      'Z': '2',
      'S': '5',
      'B': '8',
    };
    var repaired = value.toUpperCase();
    for (final replacement in replacements.entries) {
      repaired = repaired.replaceAll(replacement.key, replacement.value);
    }
    return repaired;
  }

  String _onlyDigits(String value) {
    return _repairDigitConfusions(value).replaceAll(RegExp(r'[^0-9]'), '');
  }

  int _topPositionBonus(
    BillOcrLine line,
    double pageBottom, {
    required int maximum,
  }) {
    final ratio = (line.top / pageBottom).clamp(0.0, 1.0);
    return ((1 - ratio) * maximum).round();
  }

  int _bottomPositionBonus(
    BillOcrLine line,
    double pageBottom, {
    required int maximum,
  }) {
    final ratio = ((line.top + line.height) / pageBottom).clamp(0.0, 1.0);
    return (ratio * maximum).round();
  }

  T? _confidentBest<T>(
    List<_Candidate<T>> candidates, {
    required int minimumScore,
  }) {
    if (candidates.isEmpty) return null;
    final bestByValue = <T, int>{};
    for (final candidate in candidates) {
      final previous = bestByValue[candidate.value];
      if (previous == null || candidate.score > previous) {
        bestByValue[candidate.value] = candidate.score;
      }
    }
    final ranked = bestByValue.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (ranked.first.value < minimumScore) return null;
    if (ranked.length > 1 && ranked.first.value - ranked[1].value < 15) {
      return null;
    }
    return ranked.first.key;
  }

  String _isoDate(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

class _Candidate<T> {
  const _Candidate(this.value, this.score);

  final T value;
  final int score;
}
