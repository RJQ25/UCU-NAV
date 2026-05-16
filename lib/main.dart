import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart'; 
import 'dashboard_screen.dart'; 

void main() async { 
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    await Firebase.initializeApp(); 
    print("✅ Firebase initialized successfully!");
  } catch (e) {
    print("⚠️ Firebase Error: $e");
  }
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UCU NAV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF3B5A9A),
        scaffoldBackgroundColor: Colors.white,
      ),
      // Set the default launch screen back to your awesome 3D Dashboard
      home: const DashboardScreen(
        userName: "Developer", 
        userCourse: "Admin",
      ), 
    );
  }
}