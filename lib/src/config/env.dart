import 'package:dotenv/dotenv.dart';

class Env {
  static final DotEnv _env = DotEnv(includePlatformEnvironment: true)..load();
  static String get mongoUri =>
      _env['MONGO_URI'] ?? 'mongodb://localhost:27017/whatnow';
  static String get jwtSecret =>
      _env['JWT_SECRET'] ?? 'development-only-change-this-secret';
  static String get appEnv => _env['APP_ENV'] ?? 'development';
  static String get appOrigin => _env['APP_ORIGIN'] ?? 'http://localhost:3000';
  static bool get secureCookies => appOrigin.startsWith('https://');
  static int get port => int.tryParse(_env['PORT'] ?? '8080') ?? 8080;
  static String get googleClientId => _env['GOOGLE_CLIENT_ID'] ?? '';
  static String get cloudName => _env['CLOUDINARY_CLOUD_NAME'] ?? '';
  static String get cloudKey => _env['CLOUDINARY_API_KEY'] ?? '';
  static String get cloudSecret => _env['CLOUDINARY_API_SECRET'] ?? '';
  static String get sendGridKey => _env['SENDGRID_API_KEY'] ?? '';
  static String get mailFrom => _env['MAIL_FROM'] ?? '';
  static String get adminSeedPassword => _env['ADMIN_SEED_PASSWORD'] ?? '';
  static String get openAiKey => _env['OPENAI_API_KEY'] ?? '';
  static String get openAiModel => _env['OPENAI_MODEL'] ?? 'gpt-4o-mini';
  static List<String> get adminEmails => (_env['ADMIN_EMAILS'] ?? '')
      .split(',')
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toList();
}
