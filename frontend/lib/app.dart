import 'package:flutter/material.dart';

import 'api/api_client.dart';
import 'screens/home_screen.dart';

class ClinicaApp extends StatelessWidget {
  const ClinicaApp({super.key, this.apiClient});

  final ApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Expedientes clínicos',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F6E6E)),
        useMaterial3: true,
      ),
      home: HomeScreen(apiClient: apiClient),
    );
  }
}
