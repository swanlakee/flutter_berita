// lib/main.dart
import 'package:flutter/material.dart';
import 'services/api_service.dart';
import 'screens/login_screen.dart';
import 'screens/news_list_screen.dart';

void main() {
  final apiService = ApiService(); // SATU instance untuk seluruh app
  runApp(MyApp(apiService: apiService));
}

class MyApp extends StatelessWidget {
  final ApiService apiService;
  const MyApp({super.key, required this.apiService});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Portal Berita',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      home: LoginScreen(apiService: apiService),
      onGenerateRoute: (settings) {
        if (settings.name == '/news') {
          return MaterialPageRoute(
            builder: (_) => NewsListScreen(apiService: apiService),
          );
        }
        return null;
      },
    );
  }
}
