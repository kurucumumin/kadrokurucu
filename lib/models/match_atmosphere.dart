const defaultMatchVenue = 'Doğuş Spor Tesisi';
const matchVenues = [defaultMatchVenue, 'Karakol'];
String normalizeMatchVenue(String value) {
  final clean = value.trim();
  final lower = clean.toLowerCase();
  if (clean.isEmpty || lower.contains('doğuş') || lower.contains('dogus')) return defaultMatchVenue;
  if (lower.contains('karakol')) return 'Karakol';
  return clean; // Existing historical/custom venue retained when editing.
}
const weatherLabels = <String, String>{
  '': 'Belirtilmedi', 'sunny': 'Güneşli', 'cloudy': 'Bulutlu',
  'rain': 'Yağmurlu', 'snow': 'Karlı', 'windy': 'Rüzgarlı', 'fog': 'Sisli',
};
String atmosphereLabel(String condition, int? temperature) => [
  if (condition.isNotEmpty) weatherLabels[condition] ?? condition,
  if (temperature != null) '$temperature °C',
].join(' · ');
