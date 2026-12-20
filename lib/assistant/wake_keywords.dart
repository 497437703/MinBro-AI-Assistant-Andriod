/// Encode a Chinese wake phrase for sherpa-onnx KWS tokens.
/// Tokens split initial/final, e.g. 小智 → `x iǎo zh ì @小智`.
library;

const kDefaultEncodedWake = 'x iǎo zh ì @小智';

const _initials = [
  'zh',
  'ch',
  'sh',
  'b',
  'p',
  'm',
  'f',
  'd',
  't',
  'n',
  'l',
  'g',
  'k',
  'h',
  'j',
  'q',
  'x',
  'r',
  'z',
  'c',
  's',
  'y',
  'w',
];

/// Compact pinyin (with tone marks) for wake-word characters.
const kWakeCharPinyin = <String, String>{
  '小': 'xiǎo',
  '智': 'zhì',
  '你': 'nǐ',
  '好': 'hǎo',
  '爱': 'ài',
  '同': 'tóng',
  '学': 'xué',
  '助': 'zhù',
  '手': 'shǒu',
  '时': 'shí',
  '钟': 'zhōng',
  '天': 'tiān',
  '气': 'qì',
  '米': 'mǐ',
  '艺': 'yì',
  '问': 'wèn',
  '西': 'xī',
  '林': 'lín',
  '美': 'měi',
  '丽': 'lì',
  '军': 'jūn',
  '哥': 'gē',
  '蛋': 'dàn',
  '请': 'qǐng',
  '说': 'shuō',
  '话': 'huà',
  '开': 'kāi',
  '始': 'shǐ',
  '听': 'tīng',
  '我': 'wǒ',
  '的': 'de',
  '一': 'yī',
  '二': 'èr',
  '三': 'sān',
  '四': 'sì',
  '五': 'wǔ',
  '六': 'liù',
  '七': 'qī',
  '八': 'bā',
  '九': 'jiǔ',
  '零': 'líng',
  '大': 'dà',
  '白': 'bái',
  '明': 'míng',
  '星': 'xīng',
  '宝': 'bǎo',
  '贝': 'bèi',
  '家': 'jiā',
  '里': 'lǐ',
  '布': 'bù',
  '飞': 'fēi',
  '乐': 'lè',
};

String encodeWakeKeywords(String phrase) {
  final compact = phrase.replaceAll(RegExp(r'\s+'), '').trim();
  if (compact.isEmpty) return kDefaultEncodedWake;
  final tokens = <String>[];
  for (final rune in compact.runes) {
    final ch = String.fromCharCode(rune);
    if (RegExp(r'[A-Za-z]').hasMatch(ch)) {
      tokens.add(ch.toLowerCase());
      continue;
    }
    final py = kWakeCharPinyin[ch];
    if (py == null || py.isEmpty) {
      continue;
    }
    tokens.addAll(_splitSyllable(py));
  }
  if (tokens.isEmpty) return kDefaultEncodedWake;
  return '${tokens.join(' ')} @$compact';
}

List<String> _splitSyllable(String pinyin) {
  for (final initial in _initials) {
    if (pinyin.startsWith(initial) && pinyin.length > initial.length) {
      return [initial, pinyin.substring(initial.length)];
    }
  }
  return [pinyin];
}
