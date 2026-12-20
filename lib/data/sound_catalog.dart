class ClockSound {
  const ClockSound({required this.id, required this.labelZh});

  final String id;
  final String labelZh;
}

const kDefaultSoundId = 'radar';

const kClockSounds = <ClockSound>[
  ClockSound(id: 'radar', labelZh: '雷达'),
  ClockSound(id: 'ripple', labelZh: '波纹'),
  ClockSound(id: 'strings', labelZh: '弦乐'),
  ClockSound(id: 'alert', labelZh: '警报'),
  ClockSound(id: 'chime', labelZh: '晨钟'),
  ClockSound(id: 'digital', labelZh: '电子'),
  ClockSound(id: 'marimba', labelZh: '木琴'),
];

ClockSound soundById(String id) {
  return kClockSounds.firstWhere(
    (s) => s.id == id,
    orElse: () => kClockSounds.first,
  );
}
