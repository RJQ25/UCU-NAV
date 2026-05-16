import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dashboard_screen.dart';
import 'create_account_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _studentIdController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _keepMeLoggedIn = false;
  bool _isLoading = false;
  bool _isPasswordVisible = false;

  @override
  void initState() {
    super.initState();
    _checkLoginState();
  }

  @override
  void dispose() {
    _studentIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _checkLoginState() async {
    final prefs = await SharedPreferences.getInstance();
    final bool isLoggedIn = prefs.getBool('isLoggedIn') ?? false;

    if (isLoggedIn && mounted) {
      String savedName = prefs.getString('userName') ?? "User";
      String savedCourse = prefs.getString('userCourse') ?? "Student";
      String? savedPic =
          prefs.getString('userProfilePic'); // Load saved picture

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => DashboardScreen(
            userName: savedName,
            userCourse: savedCourse,
            profileImageUrl: savedPic, // Send to dashboard
          ),
        ),
      );
    }
  }

  Future<void> _handleLogin() async {
    String id = _studentIdController.text.trim().replaceAll(' ', '');
    String password = _passwordController.text.trim();

    if (id.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter both ID and Password")),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      String authEmail = "$id@ucunav.edu.ph";

      UserCredential userCredential =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: authEmail,
        password: password,
      );

      // --- FETCH DATA AND IMAGE URL FROM FIRESTORE ---
      DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .get();

      if (userDoc.exists) {
        var userData = userDoc.data() as Map<String, dynamic>;
        String name = userData['fullName'] ?? "User";
        String course = userData['courseProgram'] ?? "Student";
        String? imageUrl = userData['profileImageUrl']; // Grab the image URL

        _processSuccessfulLogin(name, course, id, imageUrl);
      } else {
        throw Exception("User profile not found in database.");
      }
    } on FirebaseAuthException catch (e) {
      String errorMessage = "Login Failed";
      if (e.code == 'user-not-found' ||
          e.code == 'invalid-credential' ||
          e.code == 'wrong-password') {
        errorMessage = 'Invalid Student ID or Password';
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(errorMessage),
              backgroundColor: const Color(0xFF800000)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _processSuccessfulLogin(
      String name, String course, String id, String? imageUrl) async {
    final prefs = await SharedPreferences.getInstance();

    // Save to memory
    await prefs.setString('userName', name);
    await prefs.setString('userCourse', course);
    if (imageUrl != null && imageUrl.isNotEmpty) {
      await prefs.setString('userProfilePic', imageUrl);
    } else {
      await prefs.remove('userProfilePic');
    }

    if (_keepMeLoggedIn) {
      await prefs.setBool('isLoggedIn', true);
      await prefs.setString('studentId', id);
    }

    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => DashboardScreen(
            userName: name,
            userCourse: course,
            profileImageUrl: imageUrl,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF003366), Color(0xFF4A1A30), Color(0xFF800000)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 30.0),
            child: Column(
              children: [
                const SizedBox(height: 40),
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFCC00).withOpacity(0.3),
                        blurRadius: 60,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Image.asset('assets/images/logo.png', height: 280),
                ),
                const SizedBox(height: 50),
                _buildGlowingTextField(
                  controller: _studentIdController,
                  hintText: "STUDENT ID NUMBER",
                ),
                const SizedBox(height: 20),
                _buildGlowingTextField(
                  controller: _passwordController,
                  hintText: "PASSWORD",
                  isPassword: !_isPasswordVisible,
                  trailingIcon: GestureDetector(
                    onTap: () => setState(
                        () => _isPasswordVisible = !_isPasswordVisible),
                    child: Container(
                      margin: const EdgeInsets.only(right: 5),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isPasswordVisible
                            ? const Color(0xFFFFCC00).withOpacity(0.15)
                            : Colors.transparent,
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Icon(
                          _isPasswordVisible
                              ? Icons.visibility
                              : Icons.visibility_off,
                          key: ValueKey<bool>(_isPasswordVisible),
                          color: _isPasswordVisible
                              ? const Color(0xFFFFCC00)
                              : Colors.white54,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 15),
                Padding(
                  padding: const EdgeInsets.only(right: 10.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SizedBox(
                        height: 20,
                        width: 20,
                        child: Checkbox(
                          value: _keepMeLoggedIn,
                          activeColor: const Color(0xFFFFCC00),
                          checkColor: Colors.black,
                          side: const BorderSide(
                              color: Colors.white70, width: 1.5),
                          onChanged: (value) =>
                              setState(() => _keepMeLoggedIn = value ?? false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text("keep me logged in",
                          style: TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                Container(
                  width: double.infinity,
                  height: 55,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFCC00).withOpacity(0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFCC00),
                      foregroundColor: const Color(0xFF003366),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30)),
                      elevation: 0,
                    ),
                    child: _isLoading
                        ? const CircularProgressIndicator(
                            color: Color(0xFF003366))
                        : const Text("LOG IN",
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 40),
                TextButton(
                  onPressed: () {
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (c) => const CreateAccountScreen()));
                  },
                  child: const Text(
                    "CREATE A TESTING ACCOUNT HERE",
                    style: TextStyle(
                      color: Color(0xFFFFCC00),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                      decorationColor: Color(0xFFFFCC00),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text("DEVELOPED BY: ",
                        style: TextStyle(color: Colors.white54, fontSize: 10)),
                    Image.asset(
                      'assets/images/MyLogo.png',
                      height: 16,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                          Icons.code,
                          color: Color(0xFFFFCC00),
                          size: 12),
                    ),
                    const Text(
                      " RICHARD JAY QUIRANTI",
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGlowingTextField({
    required TextEditingController controller,
    required String hintText,
    bool isPassword = false,
    Widget? trailingIcon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF002040).withOpacity(0.6),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white24, width: 1),
      ),
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          TextField(
            controller: controller,
            obscureText: isPassword,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
            decoration: InputDecoration(
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(vertical: 18, horizontal: 60),
              hintText: hintText,
              hintStyle: const TextStyle(
                color: Colors.white54,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
          ),
          if (trailingIcon != null)
            Padding(
                padding: const EdgeInsets.only(right: 15.0),
                child: trailingIcon),
        ],
      ),
    );
  }
}
