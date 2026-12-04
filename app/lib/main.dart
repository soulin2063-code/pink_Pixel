import 'package:flutter/material.dart';

void main() {
  runApp(const R6PlaceholderApp());
}

class R6PlaceholderApp extends StatelessWidget {
  const R6PlaceholderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'R6 Manifestations Scientifiques',
      theme: ThemeData(useMaterial3: true),
      home: const Scaffold(
        body: Center(
          child: Text('R6 Manifestations Scientifiques'),
        ),
      ),
    );
  }
}
