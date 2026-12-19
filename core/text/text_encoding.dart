import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';

/// 识别到的文本编码。
enum TextEncodingKind {
  utf8('UTF-8'),
  utf8Bom('UTF-8 BOM'),
  utf16le('UTF-16 LE'),
  utf16be('UTF-16 BE'),
  gbk('GBK'),
  big5('Big5'),
  latin1('Latin-1');

  const TextEncodingKind(this.label);

  /// 展示名，用于导入确认页提示"识别为 GBK"，不落库。
  final String label;
}

/// 解码结果。
class DecodedText {
  const DecodedText({
    required this.text,
    required this.encoding,
    required this.lossy,
  });

  final String text;
  final TextEncodingKind encoding;

  /// 是否有无法解码的字节（替换成了 U+FFFD）。
  final bool lossy;
}

/// 文本编码探测与解码。
///
/// 顺序：BOM → 文件声明的编码（XML 的 `<?xml encoding=?>`）→ 严格 UTF-8 →
/// GBK / Big5 按可信度择优 → Latin-1 兜底。只做本地判断，不联网、不依赖
/// 平台转换器。
class TextEncoding {
  const TextEncoding._();

  static const int _replacement = 0xFFFD;

  /// [declaredEncoding] 是文件内声明的编码名（如 XML 的 `GBK` / `UTF-16`）。
  /// 声明不可信时（例如声明 UTF-8 但实际是 GBK）自动回落到统计探测。
  static DecodedText decode(Uint8List bytes, {String? declaredEncoding}) {
    if (bytes.isEmpty) {
      return const DecodedText(
        text: '',
        encoding: TextEncodingKind.utf8,
        lossy: false,
      );
    }

    // 1. BOM 优先。BOM 只是提示，内容仍可能不是合法 UTF-8，失败要继续往下试。
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      try {
        return _decodeAs(
          bytes.sublist(3),
          TextEncodingKind.utf8Bom,
          () => utf8.decode(bytes.sublist(3)),
        );
      } on FormatException {
        // 落到后面的编码探测。
      }
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      try {
        return _decodeAs(
          bytes.sublist(2),
          TextEncodingKind.utf16le,
          () => _decodeUtf16(bytes.sublist(2), littleEndian: true),
        );
      } on FormatException {
        // 同上。
      }
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      try {
        return _decodeAs(
          bytes.sublist(2),
          TextEncodingKind.utf16be,
          () => _decodeUtf16(bytes.sublist(2), littleEndian: false),
        );
      } on FormatException {
        // 同上。
      }
    }

    // 1.5 没有 BOM 的 UTF-16：先按 UTF-8 试过再判断，避免把普通 UTF-8 误读成
    // 双字节。「另存为 Unicode」在少数工具链下会丢 BOM，只靠 BOM 会整本拒收。
    // （判断放在 UTF-8 之后，见下面第 3 步。）

    // 2. 文件自己声明了编码时优先按声明解码；解出来不可信再继续探测。
    if (declaredEncoding != null && declaredEncoding.trim().isNotEmpty) {
      final DecodedText? declared = _decodeDeclared(
        bytes,
        declaredEncoding.trim(),
      );
      if (declared != null) {
        return declared;
      }
    }

    // 3. 纯 ASCII / 合法 UTF-8。解出来含 NUL 说明更可能是 UTF-16，继续往下判。
    //    注意不能把 U+FFFD 当作「解错了」：合法 UTF-8 里本来就可以有替换字符
    //    （例如早先已丢失字符的文件），按 U+FFFD 否决会把它再按 GBK / Latin-1
    //    重解一遍，整本书变成另一种乱码。utf8.decode 遇到非法字节是抛异常，
    //    不需要靠替换字符来兜底。
    try {
      final String text = utf8.decode(bytes);
      if (!text.contains('\u0000')) {
        return DecodedText(
          text: text,
          encoding: TextEncodingKind.utf8,
          lossy: false,
        );
      }
    } on FormatException {
      // 继续尝试其他编码。
    }

    // 3.5 无 BOM 的 UTF-16。
    final bool? utf16LittleEndian = _sniffUtf16(bytes);
    if (utf16LittleEndian != null) {
      return _decodeAs(
        bytes,
        utf16LittleEndian
            ? TextEncodingKind.utf16le
            : TextEncodingKind.utf16be,
        () => _decodeUtf16(bytes, littleEndian: utf16LittleEndian),
      );
    }

    // 4. GBK 与 Big5：谁解出来的替换字符少、汉字多就选谁。
    // 非法字节不抛异常，换成 U+FFFD 后参与打分，避免一处坏字节导致整本书导不进来。
    // 两种编码的字节区间大面积重叠，短文本（几个字的一行 txt）经常同分；
    // 同分时取 GBK——回落 Latin-1 一定是乱码，取一种中文编码至少还有机会读。
    final String gbkText = _tryDecode(
      () => const GbkCodec(allowInvalid: true).decode(bytes),
    );
    final String big5Text = _tryDecode(
      () => const Big5Codec(allowInvalid: true).decode(bytes),
    );
    final _Plausibility gbkStats = _plausibility(gbkText);
    final _Plausibility big5Stats = _plausibility(big5Text);
    if (gbkStats.acceptable &&
        (!big5Stats.acceptable || gbkStats.score >= big5Stats.score)) {
      return DecodedText(
        text: gbkText,
        encoding: TextEncodingKind.gbk,
        lossy: gbkText.contains('\uFFFD'),
      );
    }
    if (big5Stats.acceptable &&
        (!gbkStats.acceptable || big5Stats.score > gbkStats.score)) {
      return DecodedText(
        text: big5Text,
        encoding: TextEncodingKind.big5,
        lossy: big5Text.contains('\uFFFD'),
      );
    }

    // 5. 兜底：Latin-1 永远能解。走到这里说明编码不可信，必须置 lossy，
    // 导入确认页据此提示「编码识别可能有误」。
    return DecodedText(
      text: latin1.decode(bytes),
      encoding: TextEncodingKind.latin1,
      lossy: true,
    );
  }

  /// 判断字节是否像无 BOM 的 UTF-16 文本。导入入口在解码前先用它放行，
  /// 避免 UTF-16 的 NUL 被当成二进制。
  static bool looksLikeUtf16(Uint8List bytes) => _sniffUtf16(bytes) != null;

  /// 猜无 BOM UTF-16 的字节序；不像 UTF-16 时返回 `null`。
  ///
  /// 证据分两级：
  /// 1. NUL 整列落在奇数位（LE）或偶数位（BE）→ ASCII 为主的文本；
  /// 2. NUL 两侧都有（中文码位低字节常为 0）→ 按两种字节序解出的「可读字符
  ///    占比」择优。随机二进制与 UTF-8 字节对在两种字节序下都凑不够高占比。
  static bool? _sniffUtf16(Uint8List bytes) {
    if (bytes.length < 8 || bytes.length.isOdd) {
      return null;
    }
    final int limit = (bytes.length < 4096 ? bytes.length : 4096) & ~1;
    int evenZeros = 0;
    int oddZeros = 0;
    for (int i = 0; i < limit; i++) {
      if (bytes[i] != 0) {
        continue;
      }
      if (i.isEven) {
        evenZeros++;
      } else {
        oddZeros++;
      }
    }
    final int zeros = evenZeros + oddZeros;
    if (zeros >= 2 && zeros * 20 >= limit) {
      final int minority = evenZeros < oddZeros ? evenZeros : oddZeros;
      if (minority * 10 <= zeros) {
        final bool littleEndian = oddZeros >= evenZeros;
        if (_utf16Plausibility(bytes, limit, littleEndian) >= 0.85) {
          return littleEndian;
        }
        return null;
      }
    }
    // NUL 不在同一侧：按可读字符比例比较两种字节序。
    final double little = _utf16Plausibility(bytes, limit, true);
    final double big = _utf16Plausibility(bytes, limit, false);
    final double best = little >= big ? little : big;
    final double other = little >= big ? big : little;
    if (best >= 0.85 && best - other >= 0.10) {
      return little >= big;
    }
    return null;
  }

  /// 按 16 位码位统计「像正文」的比例。
  static double _utf16Plausibility(
    Uint8List bytes,
    int limit,
    bool littleEndian,
  ) {
    int total = 0;
    int readable = 0;
    for (int i = 0; i + 1 < limit; i += 2) {
      final int unit = littleEndian
          ? bytes[i] | (bytes[i + 1] << 8)
          : (bytes[i] << 8) | bytes[i + 1];
      total++;
      if (_isLikelyTextUnit(unit)) {
        readable++;
      }
    }
    return total == 0 ? 0 : readable / total;
  }

  /// 常见正文码位：ASCII 可打印、换行、中日韩汉字与标点、全角符号、
  /// 通用标点、Latin-1 字母。刻意不收扩展 A / 私用区 / 代理区，
  /// 否则「UTF-8 字节对」会伪装成汉字。
  static bool _isLikelyTextUnit(int unit) {
    if (unit == 0x09 || unit == 0x0A || unit == 0x0D || unit == 0xFEFF) {
      return true;
    }
    if (unit >= 0x20 && unit <= 0x7E) {
      return true;
    }
    if (unit >= 0x00A0 && unit <= 0x00FF) {
      return true;
    }
    if (unit >= 0x2000 && unit <= 0x206F) {
      return true;
    }
    if (unit >= 0x3000 && unit <= 0x303F) {
      return true;
    }
    if (unit >= 0x4E00 && unit <= 0x9FFF) {
      return true;
    }
    if (unit >= 0xFF00 && unit <= 0xFFEF) {
      return true;
    }
    return false;
  }

  /// 按文件声明的编码名解码。声明解出来不可信（替换字符过多 / 汉字太少）
  /// 或编码名不认识时返回 `null`，让调用方继续走统计探测。
  static DecodedText? _decodeDeclared(Uint8List bytes, String rawName) {
    final String name = rawName.toLowerCase().replaceAll('_', '-');
    try {
      if (name == 'utf-8' || name == 'utf8') {
        final String text = utf8.decode(bytes);
        return DecodedText(
          text: text,
          encoding: TextEncodingKind.utf8,
          lossy: false,
        );
      }
      if (name == 'utf-16' || name == 'utf-16le' || name == 'utf16le') {
        return _decodeUtf16WithKind(bytes, littleEndian: true);
      }
      if (name == 'utf-16be' || name == 'utf16be') {
        return _decodeUtf16WithKind(bytes, littleEndian: false);
      }
      if (name == 'gbk' ||
          name == 'gb2312' ||
          name == 'gb18030' ||
          name == 'cp936' ||
          name == 'windows-936' ||
          name == 'x-gbk') {
        return _decodeDeclaredCjk(
          TextEncodingKind.gbk,
          const GbkCodec(allowInvalid: true).decode(bytes),
        );
      }
      if (name == 'big5' ||
          name == 'big-5' ||
          name == 'cp950' ||
          name == 'x-big5') {
        return _decodeDeclaredCjk(
          TextEncodingKind.big5,
          const Big5Codec(allowInvalid: true).decode(bytes),
        );
      }
      if (name == 'latin1' ||
          name == 'latin-1' ||
          name == 'iso-8859-1' ||
          name == 'windows-1252' ||
          name == 'cp1252') {
        return DecodedText(
          text: latin1.decode(bytes),
          encoding: TextEncodingKind.latin1,
          lossy: false,
        );
      }
    } catch (_) {
      // 声明与实际字节不符时交给统计探测。
    }
    return null;
  }

  static DecodedText? _decodeDeclaredCjk(TextEncodingKind kind, String text) {
    final _Plausibility stats = _plausibility(text);
    // 声明是强证据：xml / html 的标签会让汉字占比很低，不能套用统计探测的
    // 25% 阈值；只要替换字符不超过 2% 就按声明采信。
    if (stats.length == 0 || stats.replacements * 50 > stats.length) {
      return null;
    }
    return DecodedText(
      text: text,
      encoding: kind,
      lossy: text.contains('\uFFFD'),
    );
  }

  static DecodedText _decodeUtf16WithKind(
    Uint8List bytes, {
    required bool littleEndian,
  }) {
    Uint8List body = bytes;
    if (bytes.length >= 2) {
      if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
        body = bytes.sublist(2);
      } else if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
        body = bytes.sublist(2);
      }
    }
    return _decodeAs(
      body,
      littleEndian ? TextEncodingKind.utf16le : TextEncodingKind.utf16be,
      () => _decodeUtf16(body, littleEndian: littleEndian),
    );
  }

  /// 编码器抛异常时退回空串，让打分逻辑决定谁更像正文。
  static String _tryDecode(String Function() decode) {
    try {
      return decode();
    } catch (_) {
      return '';
    }
  }

  static DecodedText _decodeAs(
    Uint8List bytes,
    TextEncodingKind kind,
    String Function() decode,
  ) {
    final String text = decode();
    return DecodedText(
      text: text,
      encoding: kind,
      lossy: text.contains('\uFFFD'),
    );
  }

  static String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
    final List<int> units = <int>[];
    for (int i = 0; i + 1 < bytes.length; i += 2) {
      units.add(
        littleEndian
            ? bytes[i] | (bytes[i + 1] << 8)
            : (bytes[i] << 8) | bytes[i + 1],
      );
    }
    return String.fromCharCodes(units);
  }

  /// 可信度打分：汉字/标点加分，替换字符重罚；同时记录汉字占比，
  /// 避免「只解出一个汉字」就被判成中文编码。
  static _Plausibility _plausibility(String text) {
    int score = 0;
    int cjk = 0;
    int replacements = 0;
    int length = 0;
    for (final int rune in text.runes) {
      length++;
      if (rune == _replacement) {
        score -= 20;
        replacements++;
      } else if (_isCjk(rune)) {
        score += 3;
        cjk++;
      } else if (rune >= 0x80) {
        // 非 ASCII、非汉字：可能是被误解码的噪声，轻微扣分。
        score -= 1;
      }
    }
    return _Plausibility(
      score: score,
      cjk: cjk,
      length: length,
      replacements: replacements,
    );
  }

  static bool _isCjk(int rune) {
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0x3000 && rune <= 0x303F);
  }
}

/// 一次解码的可信度统计。
class _Plausibility {
  const _Plausibility({
    required this.score,
    required this.cjk,
    required this.length,
    required this.replacements,
  });

  final int score;
  final int cjk;
  final int length;
  final int replacements;

  /// 可判定为 CJK 编码：替换字符不超过 2%、汉字占比至少 25%、总分为正。
  /// 任何一条不满足都回落到 Latin-1 并提示 lossy。
  bool get acceptable =>
      length > 0 &&
      replacements * 50 <= length &&
      cjk * 4 >= length &&
      score > 0;
}
