class PublicCrossLink {
  const PublicCrossLink._();

  static const baseUrl = String.fromEnvironment(
    'KREUZFINDER_BASE_URL',
    defaultValue: 'https://meine-domain.de',
  );

  static Uri forCross(int id) {
    final base = Uri.parse(baseUrl);
    return base.replace(path: '/cross/$id', query: null, fragment: null);
  }
}
