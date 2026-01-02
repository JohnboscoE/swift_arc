import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'package:device_preview/device_preview.dart';
import 'package:swift_arc/screens/home_screen.dart';
import 'package:swift_arc/screens/receive_screen.dart';
import 'package:swift_arc/screens/send_screen.dart';
import 'package:swift_arc/services/auth_service.dart';
import 'package:swift_arc/services/wallet_service.dart';
import 'package:swift_arc/screens/welcome_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp(
    options: kIsWeb ? const FirebaseOptions(
        apiKey: "AIzaSyCT4V2515h5CAuhUtcHZ29q5Db6tBDMPLQ",
        authDomain: "swiftarc-922b4.firebaseapp.com",
        projectId: "swiftarc-922b4",
        storageBucket: "swiftarc-922b4.firebasestorage.app",
        messagingSenderId: "281221346124",
        appId: "1:281221346124:web:c13113c899b10f1f1255e9",
        measurementId: "G-9GW0CW7ZCX"
    ) : null,
  );

  runApp(
    // Only enable DevicePreview on desktop platforms, not web
    kIsWeb
        ? MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService()),
        ChangeNotifierProvider(create: (_) => WalletService()),
      ],
      child: const MyApp(),
    )
        : DevicePreview(
      enabled: !kIsWeb,
      builder: (context) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthService()),
          ChangeNotifierProvider(create: (_) => WalletService()),
        ],
        child: const MyApp(),
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      useInheritedMediaQuery: true,
      locale: kIsWeb ? null : DevicePreview.locale(context),
      builder: kIsWeb ? null : DevicePreview.appBuilder,
      debugShowCheckedModeBanner: false,
      title: 'SwiftArc',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0D0D12),
        useMaterial3: true,
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const WelcomeScreen(),
        '/home': (context) => const HomeScreen(),
        '/send': (context) => const SendScreen(),
        '/receive': (context) => const ReceiveScreen(),
      },
    );
  }
}