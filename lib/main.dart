import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'config/app_config.dart';
import 'screens/home_screen.dart';
import 'services/model_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Restore user preferences (detection confidence threshold, defaults to 50%)
  await AppConfig.loadSettings();

  // Lock to portrait mode for consistent camera and leaf scanning UX
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Set immersive dark status bar styling
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0D130E),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final modelService = ModelService();
  runApp(BananaLeafDetectorApp(modelService: modelService));
}

class BananaLeafDetectorApp extends StatelessWidget {
  final ModelService modelService;

  const BananaLeafDetectorApp({super.key, required this.modelService});

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF00E676);

    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0D130E),
        colorScheme: ColorScheme.dark(
          primary: primaryGreen,
          secondary: const Color(0xFF00B0FF),
          surface: const Color(0xFF161F18),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
        ),
      ),
      home: HomeScreen(modelService: modelService),
    );
  }
}
