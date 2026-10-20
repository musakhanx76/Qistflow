import 'package:flutter/material.dart';
import 'screens/login_screen.dart';

void main() {
  runApp(const QistFlowApp());
}

class QistFlowApp extends StatelessWidget {
  const QistFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QistFlow ERP',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F4C81)),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}