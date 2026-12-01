/// Preset de horário do dia / iluminação da cena 3D.
enum TimeOfDayPreset {
  day,
  sunset,
  night;

  String get labelPt {
    switch (this) {
      case TimeOfDayPreset.day:
        return 'Dia';
      case TimeOfDayPreset.sunset:
        return 'Pôr do Sol';
      case TimeOfDayPreset.night:
        return 'Noite';
    }
  }
}
