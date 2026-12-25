import 'dart:typed_data';

/// IEEE 11073 16-bit SFLOAT (little-endian): 4-бит экспонента + 12-бит мантисса.
double parseSfloat(Uint8List b, int off) {
  final raw = (b[off + 1] << 8) | b[off];
  int mantissa = raw & 0x0FFF;
  if (mantissa >= 0x800) mantissa -= 0x1000;
  int exponent = (raw >> 12) & 0xF;
  if (exponent >= 8) exponent -= 16;
  double r = 1.0;
  if (exponent >= 0) {
    for (var i = 0; i < exponent; i++) r *= 10;
  } else {
    for (var i = 0; i < -exponent; i++) r /= 10;
  }
  return mantissa * r;
}

class GlucosePacket {
  final int sequence;
  final DateTime time;
  final int timeOffsetMin;
  final double valueMgDl;
  final double valueMmol;
  GlucosePacket({
    required this.sequence,
    required this.time,
    required this.timeOffsetMin,
    required this.valueMgDl,
    required this.valueMmol,
  });
}

/// Парсер Glucose Measurement (0x2A18).
/// Глюкометр хранит время в UTC, а в пакете есть Time Offset (минуты от UTC).
/// Применяем offset, чтобы получить локальное время.
GlucosePacket? parseGlucoseMeasurement(Uint8List d,
    {List<String>? debugCandidates}) {
  if (d.length < 10) return null;
  int i = 0;
  final flags = d[i++];
  final seq = d[i] | (d[i + 1] << 8);
  i += 2;
  final year = d[i] | (d[i + 1] << 8);
  final time =
      DateTime(year, d[i + 2], d[i + 3], d[i + 4], d[i + 5], d[i + 6]);
  i += 7;
  int offset = 0;
  if ((flags & 0x01) != 0 && i + 1 < d.length) {
    offset = d[i] | (d[i + 1] << 8);
    if (offset > 32767) offset -= 65536;
    i += 2;
  }

  // Применяем смещение: глюкометр хранит UTC, offset = локальное - UTC
  final localTime = time.add(Duration(minutes: offset));

  debugCandidates?.clear();
  double? mgdl;

  // 1) Стандартный SFLOAT в текущей позиции
  if (i + 1 < d.length) {
    final v = parseSfloat(d, i);
    if (v > 30 && v < 600) {
      mgdl = v;
    } else {
      debugCandidates?.add('SFLOAT@i$i=${v.round()}');
    }
  }
  // 2) uint8 mg/dL — формат Roche Accu-Chek Instant
  if (mgdl == null && i < d.length) {
    final v = d[i].toDouble();
    if (v >= 20 && v <= 600) {
      mgdl = v;
    } else {
      debugCandidates?.add('u8@i$i=${v.round()}');
    }
  }
  // 3) uint8 на байт позже (запасной вариант)
  if (mgdl == null && i + 1 < d.length) {
    final v = d[i + 1].toDouble();
    if (v >= 20 && v <= 600) {
      mgdl = v;
    }
  }
  if (mgdl == null) return null;

  return GlucosePacket(
    sequence: seq,
    time: localTime,
    timeOffsetMin: offset,
    valueMgDl: mgdl,
    valueMmol: mgdl / 18.0182,
  );
}
