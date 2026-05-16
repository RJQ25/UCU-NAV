import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart'; // Added Cropper
import 'package:shared_preferences/shared_preferences.dart';
import 'dashboard_screen.dart';

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _courseController = TextEditingController();
  final TextEditingController _studentIdController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController(); // Added Confirm Password

  File? _imageFile;
  bool _isLoading = false;
  bool _isPasswordVisible = false; // Added eye toggle
  bool _isConfirmPasswordVisible = false; // Added eye toggle

  @override
  void dispose() {
    _nameController.dispose();
    _courseController.dispose();
    _studentIdController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // --- UPDATED: IMAGE PICKER + 1:1 CROPPER ---
  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 50);

    if (pickedFile != null) {
      // Launch the cropper
      CroppedFile? croppedFile = await ImageCropper().cropImage(
        sourcePath: pickedFile.path,
        aspectRatio:
            const CropAspectRatio(ratioX: 1, ratioY: 1), // Force 1:1 Square
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Profile Picture',
            toolbarColor: const Color(0xFF003366),
            toolbarWidgetColor: Colors.white,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true, // Lock it so they can't change the shape
          ),
          IOSUiSettings(
            title: 'Crop Profile Picture',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
          ),
        ],
      );

      if (croppedFile != null) {
        setState(() {
          _imageFile = File(croppedFile.path);
        });
      }
    }
  }

  Future<String?> _uploadImage(String uid) async {
    if (_imageFile == null) return null;
    try {
      Reference ref = FirebaseStorage.instance
          .ref()
          .child('profile_pics')
          .child('$uid.jpg');
      UploadTask uploadTask = ref.putFile(_imageFile!);
      TaskSnapshot snapshot = await uploadTask;
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      debugPrint("Storage Error: $e");
      return null;
    }
  }

  Future<void> _handleCreateAccount() async {
    String name = _nameController.text.trim();
    String course = _courseController.text.trim();
    String id = _studentIdController.text.trim().replaceAll(' ', '');
    String password = _passwordController.text.trim();
    String confirmPassword = _confirmPasswordController.text.trim();

    if (name.isEmpty ||
        course.isEmpty ||
        id.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Please fill in all fields"),
            backgroundColor: Colors.red),
      );
      return;
    }

    // --- ADDED: PASSWORD MATCH VALIDATION ---
    if (password != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Passwords do not match!"),
            backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      String authEmail = "$id@ucunav.edu.ph";

      UserCredential userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: authEmail,
        password: password,
      );

      String? imageUrl = await _uploadImage(userCredential.user!.uid);

      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set({
        'fullName': name,
        'courseProgram': course,
        'studentId': id,
        'profileImageUrl': imageUrl,
        'createdAt': FieldValue.serverTimestamp(),
        'savedBuildings': [],
      });

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('userName', name);
      await prefs.setString('userCourse', course);
      if (imageUrl != null && imageUrl.isNotEmpty) {
        await prefs.setString('userProfilePic', imageUrl);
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Registration Failed: ${e.toString()}"),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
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
                const Text(
                  "CREATE ACCOUNT",
                  style: TextStyle(
                    color: Color(0xFFFFCC00),
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                GestureDetector(
                  onTap: _pickImage,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 50,
                        backgroundColor: Colors.white24,
                        backgroundImage:
                            _imageFile != null ? FileImage(_imageFile!) : null,
                        child: _imageFile == null
                            ? const Icon(Icons.person,
                                size: 50, color: Colors.white)
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xFFFFCC00),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.camera_alt,
                              size: 18, color: Colors.black),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                _buildGlowingTextField(
                  controller: _nameController,
                  hintText: "FULL NAME (Ex: Quiranti, Richard)",
                ),
                const SizedBox(height: 15),
                _buildGlowingTextField(
                  controller: _courseController,
                  hintText: "COURSE (Ex: BSIT, BSEE, BSBA)",
                ),
                const SizedBox(height: 15),
                _buildGlowingTextField(
                  controller: _studentIdController,
                  hintText: "STUDENT ID (Ex: 20243754)",
                ),
                const SizedBox(height: 15),

                // --- UPDATED: PASSWORD FIELD WITH EYE ICON ---
                _buildGlowingTextField(
                  controller: _passwordController,
                  hintText: "PASSWORD (Min. 6 chars)",
                  isPassword: !_isPasswordVisible,
                  trailingIcon: _buildEyeIcon(
                    isVisible: _isPasswordVisible,
                    onTap: () => setState(
                        () => _isPasswordVisible = !_isPasswordVisible),
                  ),
                ),
                const SizedBox(height: 15),

                // --- ADDED: CONFIRM PASSWORD FIELD WITH EYE ICON ---
                _buildGlowingTextField(
                  controller: _confirmPasswordController,
                  hintText: "CONFIRM PASSWORD",
                  isPassword: !_isConfirmPasswordVisible,
                  trailingIcon: _buildEyeIcon(
                    isVisible: _isConfirmPasswordVisible,
                    onTap: () => setState(() =>
                        _isConfirmPasswordVisible = !_isConfirmPasswordVisible),
                  ),
                ),

                const SizedBox(height: 40),
                Container(
                  width: double.infinity,
                  height: 55,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFCC00).withOpacity(0.4),
                        blurRadius: 20,
                        spreadRadius: 1,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleCreateAccount,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFCC00),
                      foregroundColor: const Color(0xFF003366),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                      elevation: 0,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 25,
                            width: 25,
                            child: CircularProgressIndicator(
                                color: Color(0xFF003366), strokeWidth: 3),
                          )
                        : const Text(
                            "REGISTER & LOGIN",
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1),
                          ),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Helper widget for the animated eye icon
  Widget _buildEyeIcon({required bool isVisible, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 5),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isVisible
              ? const Color(0xFFFFCC00).withOpacity(0.15)
              : Colors.transparent,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Icon(
            isVisible ? Icons.visibility : Icons.visibility_off,
            key: ValueKey<bool>(isVisible),
            color: isVisible ? const Color(0xFFFFCC00) : Colors.white54,
            size: 22,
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
              child: trailingIcon,
            ),
        ],
      ),
    );
  }
}
