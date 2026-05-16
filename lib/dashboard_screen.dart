import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // NEW: Firebase Firestore added!
import 'dart:math' as math;
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'developer_tool.dart'; 
import 'login_screen.dart'; 

class GeminiSparkle extends StatelessWidget {
  final double size;
  final Color color;

  const GeminiSparkle({super.key, this.size = 24.0, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _GeminiSparklePainter(color: color),
    );
  }
}

class _GeminiSparklePainter extends CustomPainter {
  final Color color;
  _GeminiSparklePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path();
    final w = size.width;
    final h = size.height;

    path.moveTo(w / 2, 0);
    path.quadraticBezierTo(w / 2, h / 2, w, h / 2);
    path.quadraticBezierTo(w / 2, h / 2, w / 2, h);
    path.quadraticBezierTo(w / 2, h / 2, 0, h / 2);
    path.quadraticBezierTo(w / 2, h / 2, w / 2, 0);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// --- 1. PERFECT VECTOR BLUEPRINT ---
class MapPolygon {
  final Path shape;
  final Color baseColor; 
  final Color? wallColor; 
  final double height; 
  final Color? borderColor; 
  final double borderWidth;
  final double zBias; 
  final String? label; 
  final double minZoom; 
  final bool flatLabel; 
  
  late final Offset center; 

  MapPolygon({
    required this.shape,
    required this.baseColor,
    this.wallColor,
    this.height = 0,
    this.borderColor,
    this.borderWidth = 1.0,
    this.zBias = 0.0,
    this.label, 
    this.minZoom = 0.0,
    this.flatLabel = false,
  }) {
    center = shape.getBounds().center;
  }
}

class DashboardScreen extends StatefulWidget {
  final String userName;
  final String userCourse;
  final String? profileImageUrl;

  const DashboardScreen({
    super.key,
    required this.userName,
    required this.userCourse,
    this.profileImageUrl,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  double _zoom = 2.0;
  double _previousZoom = 2.0;
  Offset _pan = Offset.zero;
  double _rotation = 0.0; 
  double _previousRotation = 0.0;
  
  String? _displayImageUrl;

  bool _isDarkMode = false;
  bool _is3D = true; 
  bool _isLegendExpanded = false; 
  bool _showLabels = true; 

  Path? _selectedBuildingShape;
  String? _selectedBuildingLabel;
  final TextEditingController _aiController = TextEditingController();
  List<Map<String, String>> _aiChatHistory = [];
  
  List<String> _savedBuildings = [];

  // --- UCU KNOWLEDGE BASE (THE AI'S BRAIN) ---
  final Map<String, String> ucuKnowledgeBase = {
    "General Campus": "Urdaneta City University (UCU) is a local government-funded university in Urdaneta City, Pangasinan, Philippines. It was founded in 1966 by Dr. Pedro T. Orata. The core values are Character, Competence, and Commitment.",
    "ADMINISTRATOR BLDG": "The Administrator Building houses the University President's office, the Registrar, Accounting, Cashier, and HR. It is the main hub for student enrollment and records.",
    "UCU GYMNASIUM": "The UCU Gymnasium is the main indoor facility used for physical education classes, intramural sports, university pageants, and graduation ceremonies.",
    "RESORT WORLD BLDG": "This is the primary laboratory building for the College of Hospitality and Tourism Management (CHTM) students. It features mock hotel rooms, commercial kitchens, and a dining setup for practical training.",
    "ORATA BLDG 1": "Named after the university founder, Dr. Pedro T. Orata. This building primarily houses general education classrooms.",
    "NURSING BUILDING": "Dedicated to the College of Nursing and Pharmacy, featuring medical laboratories, simulation rooms, and specialized classrooms.",
    "UNIVERSITY CANTEEN": "The main cafeteria providing meals, snacks, and a resting area for students, faculty, and staff.",
    "CLINIC 1": "The main university clinic that provides basic first aid, medical checkups, and emergency assistance to students."
  };

  @override
  void initState() {
    super.initState();
    _initProfileImage();
    _loadSavedBuildings();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _centerOnAdminBuilding(); 
    });
  }

  // --- FIREBASE: LOAD SAVED BUILDINGS ---
  Future<void> _loadSavedBuildings() async {
    try {
      // Fetch specifically for this user's account from Firebase
      final doc = await FirebaseFirestore.instance.collection('users').doc(widget.userName).get();
      if (doc.exists && doc.data()!.containsKey('savedBuildings')) {
        setState(() {
          _savedBuildings = List<String>.from(doc.data()!['savedBuildings']);
        });
      } else {
        // Fallback to local cache if no Firebase data exists yet
        final prefs = await SharedPreferences.getInstance();
        setState(() {
          _savedBuildings = prefs.getStringList('saved_buildings_${widget.userName}') ?? [];
        });
      }
    } catch (e) {
      debugPrint("Firebase Load Error: $e");
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _savedBuildings = prefs.getStringList('saved_buildings_${widget.userName}') ?? [];
      });
    }
  }

  // --- FIREBASE: TOGGLE AND SYNC SAVED BUILDINGS ---
  Future<void> _toggleSaveBuilding(String buildingName) async {
    setState(() {
      if (_savedBuildings.contains(buildingName)) {
        _savedBuildings.remove(buildingName);
      } else {
        _savedBuildings.add(buildingName);
      }
    });

    // Save to Firebase Cloud
    try {
      await FirebaseFirestore.instance.collection('users').doc(widget.userName).set({
        'savedBuildings': _savedBuildings
      }, SetOptions(merge: true)); // Merge prevents overwriting other user data
    } catch (e) {
      debugPrint("Firebase Sync Error: $e");
    }

    // Save locally as a backup
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('saved_buildings_${widget.userName}', _savedBuildings);
  }

  void _navigateToBuilding(String buildingName) {
    final elements = _generateMapElements();
    try {
      final target = elements.firstWhere((e) => e.label == buildingName);
      final size = MediaQuery.of(context).size;
      
      setState(() {
        _zoom = 3.5; 
        _rotation = 0.0; 
        
        double scaledDx = 200 + (target.center.dx - 200) * _zoom;
        double scaledDy = 350 + (target.center.dy - 350) * _zoom;
        
        _pan = Offset(
          (size.width / 2) - scaledDx,
          (size.height / 2) - scaledDy
        );
        
        _selectedBuildingShape = target.shape;
        _selectedBuildingLabel = buildingName;
        
        _aiChatHistory = [
          {
            "sender": "ai", 
            "text": "Hello! I am UCU NAV AI. What would you like to know about $buildingName?"
          }
        ];
        _aiController.clear();
      });
    } catch (e) {
      debugPrint("Building not found on map.");
    }
  }

  void _centerOnAdminBuilding() {
    final elements = _generateMapElements();
    try {
      final target = elements.firstWhere((e) => e.label == "ADMINISTRATOR BLDG");
      final size = MediaQuery.of(context).size;
      
      setState(() {
        _zoom = 3.0; 
        _rotation = 0.0; 
        
        double scaledDx = 200 + (target.center.dx - 200) * _zoom;
        double scaledDy = 350 + (target.center.dy - 350) * _zoom;
        
        _pan = Offset(
          (size.width / 2) - scaledDx,
          (size.height / 2) - scaledDy
        );
      });
    } catch (e) {
      final size = MediaQuery.of(context).size;
      setState(() {
        _zoom = 2.0;
        _rotation = 0.0;
        _pan = Offset((size.width - 400) / 2, (size.height - 700) / 2);
      });
    }
  }

  void _onMapTap(Offset localPosition, List<MapPolygon> elements) {
    double extrudeX = -math.sin(_rotation);
    double extrudeY = -math.cos(_rotation);
    
    MapPolygon? tappedBuilding;
    
    List<MapPolygon> hitList = List<MapPolygon>.from(elements.reversed);
    for (var el in hitList) {
      if (el.baseColor == Colors.transparent) continue; 
      
      double xOff = 0; double yOff = 0;
      if (_is3D && el.height > 0) {
        xOff = extrudeX * el.height;
        yOff = extrudeY * el.height;
      }
      
      if (el.shape.shift(Offset(xOff, yOff)).contains(localPosition)) {
        tappedBuilding = el;
        break;
      }
    }

    if (tappedBuilding == null) {
      setState(() {
        _selectedBuildingShape = null;
        _selectedBuildingLabel = null;
        FocusScope.of(context).unfocus(); 
      });
      return;
    }

    String? closestLabel;
    double minDistance = double.infinity;
    
    for (var el in elements) {
      if (el.label != null && el.label!.isNotEmpty) {
        double dist = (el.center - tappedBuilding.center).distance;
        if (dist < minDistance) {
          minDistance = dist;
          closestLabel = el.label;
        }
      }
    }
    
    setState(() {
      _selectedBuildingShape = tappedBuilding?.shape;
      _selectedBuildingLabel = closestLabel;
      
      _aiChatHistory = [
        {
          "sender": "ai", 
          "text": "Hello! I am UCU NAV AI. What would you like to know about ${closestLabel ?? 'this area'}?"
        }
      ];
      _aiController.clear();
    });
  }

  Future<void> _sendAIMessage() async {
    if (_aiController.text.trim().isEmpty) return;
    
    String userMessage = _aiController.text.trim();
    String currentContext = _selectedBuildingLabel ?? "General Campus";

    setState(() {
      _aiChatHistory.add({"sender": "user", "text": userMessage});
      _aiController.clear();
      _aiChatHistory.add({"sender": "ai", "text": "Connecting to UCU NAV AI..."}); 
    });

    const String rawApiKey = "AIzaSyA7jG8T2tKvHPxdhoe5zxqncFeE4IqmvvA"; 
    final String apiKey = rawApiKey.trim(); 

    // Handle context routing if the user clicked the Star AI Logo
    String lookupContext = currentContext == "UCU NAV AI" ? "General Campus" : currentContext;
    String buildingFacts = ucuKnowledgeBase[lookupContext] ?? "This is a designated area inside the Urdaneta City University campus.";

    String superPrompt = """
      System Role: You are 'UCU NAV AI', the official and helpful navigation assistant for Urdaneta City University (UCU).
      Current Context: $lookupContext.
      Hidden Facts about this location: $buildingFacts
      Instructions: Use the hidden facts to confidently answer the user's question. Be concise and friendly.
      User Question: $userMessage
    """;

    List<String> modelPriority = [
      'gemini-2.5-flash', 
      'gemini-1.5-flash-latest', 
      'gemini-1.5-flash'
    ];

    bool success = false;

    for (String modelName in modelPriority) {
      if (success) break;

      final url = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$modelName:generateContent?key=$apiKey');

      try {
        final response = await http.post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            "contents": [{
              "parts": [{
                "text": superPrompt 
              }]
            }]
          }),
        );

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          String aiResponse = data['candidates'][0]['content']['parts'][0]['text'];
          
          setState(() {
            _aiChatHistory.removeLast();
            _aiChatHistory.add({"sender": "ai", "text": aiResponse});
          });
          success = true;
        } else if (response.statusCode == 503 || response.statusCode == 429) {
          continue; 
        } else {
          final errorData = jsonDecode(response.body);
          String exactError = errorData['error']['message'] ?? "Unknown Error";
          setState(() {
            _aiChatHistory.removeLast();
            _aiChatHistory.add({"sender": "ai", "text": "System Error: $exactError"});
          });
          return;
        }
      } catch (e) {
        debugPrint("Network error on $modelName: $e");
      }
    }

    if (!success) {
      setState(() {
        _aiChatHistory.removeLast();
        _aiChatHistory.add({"sender": "ai", "text": "I'm having trouble reaching the campus servers. Please check your connection and try again in a moment!"});
      });
    }
  }

  List<MapPolygon> _generateMapElements() {
    final Color roofColor = _isDarkMode ? const Color(0xFF2A3D66) : const Color(0xFF3B5A9A); 
    final Color wallColor = _isDarkMode ? const Color(0xFF15223E) : const Color(0xFF22365C); 
    final Color logoRed = _isDarkMode ? const Color(0xFF991A1A) : const Color(0xFFD32F2F); 
    final Color lightRed = _isDarkMode ? const Color(0xFF5E2D2D) : const Color(0xFFEF9A9A); 
    final Color logoYellow = _isDarkMode ? const Color(0xFFB38F00) : const Color(0xFFFFCC00); 
    final Color lightYellow = _isDarkMode ? const Color(0xFF423C1E) : const Color(0xFFFFF9C4); 
    final Color fenceColor = _isDarkMode ? const Color(0xFFB85D00) : const Color(0xFFF57C00); 
    final Color fenceWallColor = _isDarkMode ? const Color(0xFF803D00) : const Color(0xFFC15C00); 
    final Color exitColor = _isDarkMode ? const Color(0xFF801010) : const Color(0xFFB71C1C); 
    final Color exitWallColor = _isDarkMode ? const Color(0xFF4D0000) : const Color(0xFF7F0000); 
    final Color entranceColor = _isDarkMode ? const Color(0xFF1E5620) : const Color(0xFF4CAF50);
    final Color entranceWallColor = _isDarkMode ? const Color(0xFF0F2B10) : const Color(0xFF2E7D32);

    return [
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(101, 589), Offset(101, 594), Offset(107, 593), Offset(108, 589), Offset(101, 589)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(92, 521), Offset(95, 584), Offset(109, 582), Offset(107, 521), Offset(93, 521)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(110, 573), Offset(113, 573), Offset(112, 580), Offset(110, 580), Offset(110, 573)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(111, 521), Offset(112, 550), Offset(125, 550), Offset(124, 520), Offset(112, 521)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(131, 524), Offset(131, 530), Offset(143, 529), Offset(143, 524), Offset(131, 524)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(109, 456), Offset(143, 455), Offset(145, 519), Offset(111, 521), Offset(109, 456)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(91, 459), Offset(104, 459), Offset(105, 474), Offset(93, 476), Offset(91, 460)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(90, 436), Offset(99, 436), Offset(99, 441), Offset(97, 442), Offset(96, 445), Offset(90, 446), Offset(90, 436)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(96, 446), Offset(96, 455), Offset(100, 457), Offset(104, 454), Offset(104, 448), Offset(104, 444), Offset(100, 441), Offset(97, 443), Offset(96, 445)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(95, 420), Offset(103, 420), Offset(104, 433), Offset(93, 433), Offset(92, 427), Offset(95, 427), Offset(95, 420)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(91, 402), Offset(88, 403), Offset(88, 416), Offset(102, 416), Offset(100, 332), Offset(88, 332), Offset(91, 400)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(86, 318), Offset(101, 317), Offset(102, 328), Offset(87, 329), Offset(86, 317)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(87, 302), Offset(87, 312), Offset(102, 313), Offset(102, 302), Offset(87, 302)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(85, 275), Offset(96, 274), Offset(97, 286), Offset(85, 286), Offset(85, 274)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(86, 288), Offset(96, 288), Offset(97, 299), Offset(86, 300), Offset(86, 288)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(103, 267), Offset(84, 268), Offset(84, 235), Offset(100, 234), Offset(102, 266)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(118, 198), Offset(102, 198), Offset(105, 266), Offset(120, 265), Offset(118, 198)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(102, 181), Offset(102, 162), Offset(105, 158), Offset(121, 157), Offset(119, 142), Offset(84, 142), Offset(85, 181), Offset(102, 181)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(146, 225), Offset(137, 225), Offset(137, 235), Offset(145, 235), Offset(146, 226)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(143, 238), Offset(148, 237), Offset(149, 243), Offset(142, 244), Offset(142, 241), Offset(144, 238)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(134, 261), Offset(144, 260), Offset(145, 264), Offset(134, 266), Offset(134, 261)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(133, 320), Offset(142, 320), Offset(144, 345), Offset(138, 345), Offset(135, 342), Offset(133, 320)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(139, 362), Offset(144, 362), Offset(145, 376), Offset(140, 376), Offset(139, 362)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(168, 322), Offset(167, 330), Offset(146, 332), Offset(140, 267), Offset(153, 267), Offset(160, 322), Offset(168, 322)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(147, 264), Offset(149, 252), Offset(272, 264), Offset(271, 277), Offset(148, 264)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(273, 258), Offset(276, 258), Offset(275, 276), Offset(271, 276), Offset(273, 258)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(277, 258), Offset(295, 260), Offset(294, 278), Offset(275, 277), Offset(277, 258)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(281, 282), Offset(294, 283), Offset(290, 328), Offset(277, 327), Offset(281, 282)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(301, 255), Offset(310, 256), Offset(308, 278), Offset(299, 278), Offset(301, 254)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(310, 262), Offset(308, 278), Offset(311, 279), Offset(312, 263), Offset(311, 263)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(314, 264), Offset(318, 265), Offset(318, 271), Offset(313, 271), Offset(314, 264)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(247, 332), Offset(276, 335), Offset(275, 347), Offset(247, 345), Offset(248, 333)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(166, 338), Offset(241, 341), Offset(243, 327), Offset(169, 325), Offset(166, 338)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(226, 296), Offset(240, 296), Offset(238, 324), Offset(223, 322), Offset(226, 296)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 3, shape: _createPath([Offset(125, 129), Offset(129, 128), Offset(130, 133), Offset(125, 134), Offset(125, 129)])),
      MapPolygon(baseColor: lightYellow, wallColor: null, borderColor: logoYellow, borderWidth: 1.5, height: 0, shape: _createPath([Offset(169, 272), Offset(207, 275), Offset(205, 320), Offset(167, 318), Offset(166, 304), Offset(169, 303), Offset(170, 286), Offset(168, 285), Offset(170, 272)])),
      MapPolygon(baseColor: lightYellow, wallColor: null, borderColor: logoYellow, borderWidth: 1.5, height: 0, shape: _createPath([Offset(172, 204), Offset(198, 209), Offset(192, 238), Offset(165, 234), Offset(171, 204)])),
      MapPolygon(baseColor: lightYellow, wallColor: null, borderColor: logoYellow, borderWidth: 1.5, height: 0, shape: _createPath([Offset(101, 231), Offset(100, 184), Offset(84, 183), Offset(85, 232), Offset(101, 231)])),
      MapPolygon(baseColor: lightYellow, wallColor: null, borderColor: logoYellow, borderWidth: 1.5, height: 0, shape: _createPath([Offset(196, 196), Offset(201, 187), Offset(176, 165), Offset(170, 174), Offset(160, 170), Offset(162, 191), Offset(195, 195)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(228, 218), Offset(238, 220), Offset(233, 247), Offset(223, 245), Offset(228, 218)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(212, 213), Offset(229, 217), Offset(223, 244), Offset(207, 241), Offset(212, 214)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(203, 212), Offset(212, 214), Offset(208, 239), Offset(197, 236), Offset(202, 212)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(290, 238), Offset(284, 244), Offset(228, 197), Offset(235, 190), Offset(290, 237)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(234, 189), Offset(227, 195), Offset(168, 147), Offset(171, 142), Offset(174, 145), Offset(179, 145), Offset(234, 188)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(139, 141), Offset(139, 150), Offset(148, 150), Offset(149, 154), Offset(159, 157), Offset(171, 141), Offset(139, 141)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(140, 125), Offset(136, 125), Offset(137, 116), Offset(136, 116), Offset(135, 70), Offset(139, 68), Offset(139, 76), Offset(143, 76), Offset(141, 116), Offset(140, 119), Offset(140, 125)])),
      MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([Offset(139, 45), Offset(139, 68), Offset(142, 69), Offset(153, 58), Offset(139, 45)])),
      MapPolygon(baseColor: lightRed, wallColor: null, borderColor: logoRed, borderWidth: 1.5, height: 0, shape: _createPathWithHole([Offset(137, 164), Offset(129, 162), Offset(130, 221), Offset(133, 221), Offset(133, 226), Offset(129, 227), Offset(130, 262), Offset(121, 296), Offset(122, 338), Offset(130, 338), Offset(130, 343), Offset(122, 343), Offset(123, 447), Offset(119, 447), Offset(116, 343), Offset(107, 342), Offset(107, 338), Offset(115, 338), Offset(115, 296), Offset(124, 261), Offset(124, 227), Offset(121, 227), Offset(121, 222), Offset(124, 222), Offset(123, 158), Offset(121, 136), Offset(128, 135), Offset(127, 127), Offset(137, 125), Offset(140, 128), Offset(139, 140), Offset(139, 150), Offset(150, 155), Offset(151, 157), Offset(171, 169), Offset(169, 173), Offset(159, 167), Offset(160, 190), Offset(161, 193), Offset(174, 193), Offset(195, 198), Offset(204, 200), Offset(203, 202), Offset(178, 197), Offset(172, 196), Offset(163, 195), Offset(152, 194), Offset(162, 197), Offset(171, 199), Offset(202, 205), Offset(201, 208), Offset(182, 204), Offset(154, 199), Offset(153, 224), Offset(135, 227), Offset(136, 224), Offset(148, 222), Offset(148, 179), Offset(145, 170), Offset(136, 163)], [Offset(152, 164), Offset(157, 166), Offset(157, 191), Offset(152, 193), Offset(150, 165), Offset(153, 163)])),
      MapPolygon(baseColor: lightRed, wallColor: null, borderColor: logoRed, borderWidth: 1.5, height: 0, shape: _createPath([Offset(273, 258), Offset(219, 254), Offset(186, 252), Offset(135, 246), Offset(132, 255), Offset(133, 265), Offset(129, 273), Offset(131, 387), Offset(139, 398), Offset(138, 405), Offset(138, 410), Offset(143, 417), Offset(144, 429), Offset(146, 455), Offset(149, 456), Offset(144, 415), Offset(141, 410), Offset(140, 405), Offset(142, 397), Offset(134, 386), Offset(132, 275), Offset(135, 267), Offset(135, 257), Offset(137, 251), Offset(210, 257), Offset(273, 261), Offset(273, 258)])),
      
      // --- PERFECTLY BLENDED EXITS (Adjusted coordinates & Z-Bias to match fence) ---
      ..._createFenceSegments([Offset(148, 391), Offset(148, 407)], exitColor, exitWallColor, zBiasOffset: 0.0),
      ..._createFenceSegments([Offset(245, 345.8), Offset(242, 345.2)], exitColor, exitWallColor, zBiasOffset: 0.0),
      ..._createFenceSegments([Offset(277, 331), Offset(277, 334)], exitColor, exitWallColor, zBiasOffset: 0.0),
      ..._createFenceSegments([Offset(320, 266), Offset(320, 270)], exitColor, exitWallColor, zBiasOffset: 0.0),
      ..._createFenceSegments([Offset(127, 69.2), Offset(133, 69.8)], exitColor, exitWallColor, zBiasOffset: 0.0),
      ..._createFenceSegments([Offset(121, 69), Offset(117, 69)], entranceColor, entranceWallColor, zBiasOffset: 0.0),
      
      ..._createFenceSegments([Offset(159, 53), Offset(144, 69), Offset(145, 79), Offset(141, 141)], fenceColor, fenceWallColor),
      ..._createFenceSegments([Offset(141, 138), Offset(181, 139), Offset(317, 252), Offset(316, 261), Offset(323, 261)], fenceColor, fenceWallColor),
      ..._createFenceSegments([Offset(321, 275), Offset(315, 274), Offset(313, 293), Offset(311, 295), Offset(307, 295), Offset(299, 294), Offset(292, 333), Offset(279, 332)], fenceColor, fenceWallColor),
      ..._createFenceSegments([Offset(277, 336), Offset(277, 347), Offset(246, 346)], fenceColor, fenceWallColor),
      ..._createFenceSegments([Offset(241, 345), Offset(146, 338), Offset(148, 389)], fenceColor, fenceWallColor),
      ..._createFenceSegments([Offset(148, 409), Offset(155, 528), Offset(133, 530), Offset(133, 550), Offset(114, 552), Offset(115, 593), Offset(94, 600), Offset(77, 603), Offset(63, 139), Offset(116, 128), Offset(111, 15), Offset(107, 9)], fenceColor, fenceWallColor),
      ..._createFenceSegments([Offset(123, 46), Offset(126, 127)], fenceColor, fenceWallColor),

      // --- TEXT LABELS ---
      MapPolygon(label: "ORATA BLDG 2/CAS OFFICE", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(95, 375), Offset(96, 375), Offset(95, 376)])),
      MapPolygon(label: "UCU GYMNASIUM", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(124, 488), Offset(125, 488), Offset(124, 489)])),
      MapPolygon(label: "CEA BUILDING 2", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(92, 252), Offset(93, 252), Offset(92, 253)])),
      MapPolygon(label: "ORATA BLDG 1", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(111, 232), Offset(112, 232), Offset(111, 233)])),
      MapPolygon(label: "ADMINISTRATOR BLDG", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(95, 153), Offset(96, 153), Offset(95, 154)])),
      MapPolygon(label: "LAI BUILDING", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(257, 216), Offset(258, 216), Offset(257, 217)])),
      MapPolygon(label: "CSLD/LAW BLDG", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(204, 226), Offset(205, 226), Offset(204, 227)])),
      MapPolygon(label: "EDUC/PSYCH/TOURISM/SC", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(213, 264), Offset(214, 264), Offset(213, 265)])),
      MapPolygon(label: "TEC BLDG", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(149, 300), Offset(150, 300), Offset(149, 301)])),
      MapPolygon(label: "RESORT WORLD BLDG", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(202, 333), Offset(203, 333), Offset(202, 334)])),
      MapPolygon(label: "UCU HOTEL", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(285, 268), Offset(286, 268), Offset(285, 269)])),
      MapPolygon(label: "UNIVERSITY CANTEEN", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(261, 339), Offset(262, 339), Offset(261, 340)])),
      MapPolygon(label: "NURSING BUILDING", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(286, 302), Offset(287, 302), Offset(286, 303)])),
      MapPolygon(label: "QUADRANGLE", height: 0, flatLabel: false, minZoom: 0.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(187, 295), Offset(188, 295), Offset(187, 296)])),
      
      MapPolygon(label: "PWD CR", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(142, 369), Offset(143, 369), Offset(142, 370)])),
      MapPolygon(label: "RECEIVING AREA", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(98, 427), Offset(99, 427), Offset(98, 428)])),
      MapPolygon(label: "UCUPA", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(94, 351), Offset(95, 351), Offset(94, 352)])),
      MapPolygon(label: "UCU SPA", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(93, 440), Offset(94, 440), Offset(93, 441)])),
      MapPolygon(label: "FITNESS GYM", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(100, 450), Offset(101, 450), Offset(100, 451)])),
      MapPolygon(label: "MINI GYM", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(97, 465), Offset(98, 465), Offset(97, 466)])),
      MapPolygon(label: "C. R.", height: 0, flatLabel: true, minZoom: 4.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(137, 527), Offset(138, 527), Offset(137, 528)])),
      MapPolygon(label: "UPEA OFFICE/DANCE HALL", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(119, 534), Offset(120, 534), Offset(119, 535)])),
      MapPolygon(label: "SEWER TREATMENT", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(99, 550), Offset(100, 550), Offset(99, 551)])),
      MapPolygon(label: "GREEN HOME 1", height: 0, flatLabel: true, minZoom: 2.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(138, 331), Offset(139, 331), Offset(138, 332)])),
      MapPolygon(label: "GREEN HOME 2", height: 0, flatLabel: true, minZoom: 2.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(94, 322), Offset(95, 322), Offset(94, 323)])),
      MapPolygon(label: "CANTEEN", height: 0, flatLabel: true, minZoom: 2.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(95, 306), Offset(96, 306), Offset(95, 307)])),
      MapPolygon(label: "POWER ROOM", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(92, 292), Offset(93, 292), Offset(92, 293)])),
      MapPolygon(label: "POWER ROOM", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(90, 280), Offset(91, 280), Offset(90, 281)])),
      MapPolygon(label: "ENTRANCE", height: 0, flatLabel: true, minZoom: 2.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(143, 57), Offset(144, 57), Offset(143, 58)])),
      MapPolygon(label: "EVENT MANAGEMENT", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(140, 92), Offset(141, 92), Offset(140, 93)])),
      MapPolygon(label: "UDRRMO/VP ACAD", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(153, 146), Offset(154, 146), Offset(153, 147)])),
      MapPolygon(label: "LAI/NSTP ROOM", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(205, 169), Offset(206, 169), Offset(205, 170)])),
      MapPolygon(label: "HONASAN HALL", height: 0, flatLabel: true, minZoom: 2.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(230, 231), Offset(231, 231), Offset(230, 232)])),
      MapPolygon(label: "CHAPLAIN", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(217, 227), Offset(218, 227), Offset(217, 228)])),
      MapPolygon(label: "CLINIC 2", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(140, 230), Offset(141, 230), Offset(140, 231)])),
      MapPolygon(label: "CLINIC 1", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(140, 263), Offset(141, 263), Offset(140, 264)])),
      MapPolygon(label: "DENTAL CLINIC", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(145, 242), Offset(146, 242), Offset(145, 243)])),
      MapPolygon(label: "ORATA PARK", height: 0, flatLabel: true, minZoom: 2.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(231, 310), Offset(232, 310), Offset(231, 311)])),
      MapPolygon(label: "AUDIO VISUAL ROOM", height: 0, flatLabel: true, minZoom: 3.0, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(304, 267), Offset(305, 267), Offset(304, 268)])),
      MapPolygon(label: "EXIT 2", height: 0, flatLabel: true, minZoom: 3.5, baseColor: Colors.transparent, borderWidth: 0, shape: _createPath([Offset(316, 267), Offset(317, 267), Offset(316, 268)])),
    ];
  }

  List<MapPolygon> _createFenceSegments(List<Offset> points, Color bColor, Color wColor, {double zBiasOffset = 2.0}) {
    List<MapPolygon> segments = [];
    const double maxChunkSize = 8.0; 

    for (int i = 0; i < points.length - 1; i++) {
      Offset p1 = points[i];
      Offset p2 = points[i + 1];

      double distance = (p2 - p1).distance;
      int numChunks = (distance / maxChunkSize).ceil();
      numChunks = math.max(1, numChunks); 

      for (int j = 0; j < numChunks; j++) {
        Offset chunkStart = Offset.lerp(p1, p2, j / numChunks)!;
        Offset chunkEnd = Offset.lerp(p1, p2, (j + 1) / numChunks)!;

        segments.add(
          MapPolygon(
            baseColor: Colors.transparent, 
            wallColor: wColor, 
            borderColor: bColor, 
            borderWidth: 4.0, 
            height: 3, 
            zBias: zBiasOffset, 
            shape: _createLine([chunkStart, chunkEnd]),
          )
        );
      }
    }
    return segments;
  }

  Path _createPathWithHole(List<Offset> outerPoints, List<Offset> holePoints) {
    final outerPath = _createPath(outerPoints);
    final holePath = _createPath(holePoints);
    return Path.combine(PathOperation.difference, outerPath, holePath);
  }

  Path _createPath(List<Offset> points) {
    final path = Path();
    if (points.isEmpty) return path;
    
    path.moveTo(400 - points[0].dx, 700 - points[0].dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(400 - points[i].dx, 700 - points[i].dy);
    }
    path.close();
    return path;
  }

  Path _createLine(List<Offset> points) {
    final path = Path();
    if (points.isEmpty) return path;
    
    path.moveTo(400 - points[0].dx, 700 - points[0].dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(400 - points[i].dx, 700 - points[i].dy);
    }
    return path;
  }

  Future<void> _initProfileImage() async {
    if (widget.profileImageUrl != null && widget.profileImageUrl!.isNotEmpty) {
      setState(() => _displayImageUrl = widget.profileImageUrl);
    } else {
      final prefs = await SharedPreferences.getInstance();
      setState(() => _displayImageUrl = prefs.getString('userProfilePic'));
    }
  }

  void _showExpandedProfile() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFFFCC00), width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: _displayImageUrl != null && _displayImageUrl!.isNotEmpty
                    ? Image.network(
                        _displayImageUrl!,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return const SizedBox(
                            height: 300,
                            width: 300,
                            child: Center(child: CircularProgressIndicator(color: Color(0xFFFFCC00))),
                          );
                        },
                      )
                    : Container(height: 300, width: 300, color: Colors.white, child: const Icon(Icons.person, size: 150, color: Colors.grey)),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFCC00)),
              child: const Text("CLOSE", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showInstructionsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _isDarkMode ? const Color(0xFF1E293B) : Colors.white,
        title: Text("How to Use UCU NAV", style: TextStyle(color: _isDarkMode ? Colors.white : Colors.black87, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDialogRule("1", "Pinch the screen to zoom in and out of the map."),
            _buildDialogRule("2", "Drag with one finger to move around the campus."),
            _buildDialogRule("3", "Tap on any building to view its details and interact with the UCU NAV AI."),
            _buildDialogRule("4", "Use the Settings to toggle 3D View or Dark Mode."),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("GOT IT", style: TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _isDarkMode ? const Color(0xFF1E293B) : Colors.white,
        title: Text("About UCU NAV", style: TextStyle(color: _isDarkMode ? Colors.white : Colors.black87, fontWeight: FontWeight.bold)),
        content: Text(
          "UCU NAV is your ultimate campus companion. Designed specifically for Urdaneta City University students, especially freshmen, as well as new employees and campus visitors, this app ensures you never get lost.\n\nFind your classrooms, offices, and facilities with ease through an interactive 3D map and our intelligent campus AI assistant.",
          style: TextStyle(color: _isDarkMode ? Colors.white70 : Colors.black87, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CLOSE", style: TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogRule(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: const Color(0xFFFFCC00),
            child: Text(number, style: const TextStyle(color: Color(0xFF003366), fontSize: 12, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: _isDarkMode ? Colors.white70 : Colors.black87, height: 1.3))),
        ],
      ),
    );
  }

  Widget _buildDrawerItem(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: Colors.white, size: 24),
      title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
      onTap: onTap,
    );
  }

  Widget _buildExpandableTools(double currentRotation) {
    final Color buildingColor = _isDarkMode ? const Color(0xFF2A3D66) : const Color(0xFF3B5A9A);
    final Color pathColor = _isDarkMode ? const Color(0xFF5E2D2D) : const Color(0xFFEF9A9A);
    final Color exitColor = _isDarkMode ? const Color(0xFF801010) : const Color(0xFFB71C1C);
    final Color entranceColor = _isDarkMode ? const Color(0xFF1E5620) : const Color(0xFF4CAF50);
    final Color fenceColor = _isDarkMode ? const Color(0xFFB85D00) : const Color(0xFFF57C00);
    final Color fieldColor = _isDarkMode ? const Color(0xFF423C1E) : const Color(0xFFFFF9C4);

    final Color textColor = _isDarkMode ? Colors.white : const Color(0xFF22365C);
    final Color bgColor = _isDarkMode ? Colors.black.withOpacity(0.8) : Colors.white.withOpacity(0.9);

    Widget legendItem(Color color, String label) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14, 
              height: 14, 
              decoration: BoxDecoration(
                color: color, 
                borderRadius: BorderRadius.circular(3), 
                border: Border.all(color: _isDarkMode ? Colors.white30 : Colors.black26)
              )
            ),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: () => setState(() => _isLegendExpanded = !_isLegendExpanded),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        padding: EdgeInsets.all(_isLegendExpanded ? 16.0 : 0.0),
        width: _isLegendExpanded ? 150 : 100, 
        height: _isLegendExpanded ? 310 : 100, 
        decoration: BoxDecoration(
          color: _isLegendExpanded ? bgColor : Colors.transparent, 
          borderRadius: BorderRadius.circular(_isLegendExpanded ? 16 : 50),
          boxShadow: _isLegendExpanded 
              ? [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 10, offset: const Offset(2, 4))]
              : [], 
        ),
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 100, 
                height: 100,
                child: Transform.rotate(
                  angle: currentRotation,
                  child: CustomPaint(
                    painter: UCUCompassPainter(
                      isDarkMode: _isDarkMode,
                      showShadow: !_isLegendExpanded, 
                    ),
                  ),
                ),
              ),
              if (_isLegendExpanded) ...[
                const Divider(color: Colors.black26, height: 16),
                Padding(
                  padding: const EdgeInsets.only(left: 10.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("LEGEND", style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                      const SizedBox(height: 12),
                      legendItem(buildingColor, "Building"),
                      legendItem(pathColor, "Path"),
                      legendItem(entranceColor, "Entrance"),
                      legendItem(exitColor, "Exit"),
                      legendItem(fenceColor, "Fence"),
                      legendItem(fieldColor, "Field"),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color screenBgColor = _isDarkMode ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final Color primaryBlue = _isDarkMode ? const Color(0xFF1E293B) : const Color(0xFF3B5A9A);
    final Color headerRed = _isDarkMode ? const Color(0xFF8B1A1A) : const Color(0xFFD32F2F);
    
    final Color groundColor = Colors.transparent;
    final mapElementsList = _generateMapElements();
    
    final List<String> allBuildingNames = mapElementsList
        .where((e) => e.label != null && e.label!.isNotEmpty)
        .map((e) => e.label!)
        .toSet()
        .toList()..sort();

    return Scaffold(
      backgroundColor: screenBgColor, 
      appBar: AppBar(
        backgroundColor: primaryBlue,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/images/logoNoTXT.png', height: 35),
            const SizedBox(width: 8),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("UCU NAV", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: 1.0)),
                Text("Urdaneta City University Navigation", style: TextStyle(color: Colors.white70, fontSize: 8, height: 1.1)),
              ],
            ),
          ],
        ),
        actions: [
          // CUSTOM GEMINI SPARKLE ICON SHORTCUT
          IconButton(
            icon: const GeminiSparkle(size: 26, color: Colors.white), 
            tooltip: 'Ask AI Anything',
            onPressed: () {
              setState(() {
                _selectedBuildingShape = null; 
                _selectedBuildingLabel = "UCU NAV AI"; 
                _aiChatHistory = [{"sender": "ai", "text": "Hello! I am UCU NAV AI. You can ask me anything about the campus!"}];
                _aiController.clear();
              });
            },
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: primaryBlue,
        child: SafeArea(
          top: false, 
          child: Column(
            children: [
              Container(
                padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 20, bottom: 20, left: 20, right: 20),
                color: headerRed,
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: _showExpandedProfile,
                      child: CircleAvatar(
                        backgroundColor: Colors.white,
                        radius: 28,
                        backgroundImage: _displayImageUrl != null && _displayImageUrl!.isNotEmpty ? NetworkImage(_displayImageUrl!) : null,
                        child: _displayImageUrl == null || _displayImageUrl!.isEmpty ? const Icon(Icons.person, color: Color(0xFFD32F2F), size: 35) : null,
                      ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.userName, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                          Text(widget.userCourse, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    const Icon(Icons.view_week, color: Colors.white),
                  ],
                ),
              ),
              
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 10),
                  children: [
                    // TOGGLE LABELS BUTTON AT THE VERY TOP OF THE DRAWER
                    ListTile(
                      leading: Icon(_showLabels ? Icons.label : Icons.label_off, color: Colors.white, size: 24),
                      title: const Text("Show Map Labels", style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
                      trailing: Switch(
                        value: _showLabels,
                        activeColor: const Color(0xFFFFCC00),
                        onChanged: (val) {
                          setState(() {
                            _showLabels = val;
                          });
                        },
                      ),
                      onTap: () {
                        setState(() {
                          _showLabels = !_showLabels;
                        });
                      },
                    ),
                    const Divider(color: Colors.white24, height: 1),
                    
                    _buildDrawerItem(Icons.domain, "Buildings Directory", () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => BuildingDirectoryScreen(
                        isDarkMode: _isDarkMode,
                        buildings: allBuildingNames,
                        onSelect: _navigateToBuilding,
                      )));
                    }),
                    
                    _buildDrawerItem(Icons.bookmark_border, "Saved Locations", () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => SavedLocationsScreen(
                        isDarkMode: _isDarkMode,
                        savedBuildings: _savedBuildings,
                        onRemove: _toggleSaveBuilding,
                        onNavigate: _navigateToBuilding,
                      )));
                    }),
                    
                    _buildDrawerItem(Icons.help_outline, "Instructions", () {
                      Navigator.pop(context);
                      _showInstructionsDialog();
                    }),
                    
                    _buildDrawerItem(Icons.settings, "Settings & Tools", () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => SettingsScreen(
                        isDarkMode: _isDarkMode,
                        is3D: _is3D,
                        onDarkModeChanged: (val) => setState(() => _isDarkMode = val),
                        on3DModeChanged: (val) => setState(() => _is3D = val),
                      )));
                    }),
                    
                    _buildDrawerItem(Icons.info_outline, "About", () {
                      Navigator.pop(context);
                      _showAboutDialog();
                    }),
                  ],
                ),
              ),
              _buildDrawerItem(Icons.logout, "Logout", () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.clear();
                if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const LoginScreen()));
              }),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 10.0), 
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text("DEVELOPED BY: ", style: TextStyle(color: Colors.white54, fontSize: 10)),
                    Image.asset('assets/images/MyLogo.png', height: 16, errorBuilder: (c, e, s) => const Icon(Icons.code, color: Color(0xFFFFCC00), size: 12)),
                    const Text(" RICHARD JAY QUIRANTI", style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      
      body: GestureDetector(
        onScaleStart: (details) {
          _previousZoom = _zoom;
          _previousRotation = _rotation;
        },
        onScaleUpdate: (details) {
          setState(() {
            _zoom = (_previousZoom * details.scale).clamp(0.5, 10.0);
            _rotation = _previousRotation + details.rotation;
            
            double newPanX = _pan.dx + details.focalPointDelta.dx;
            double newPanY = _pan.dy + details.focalPointDelta.dy;
            
            _pan = Offset(
              newPanX.clamp(-2000.0, 2000.0), 
              newPanY.clamp(-2000.0, 2000.0)
            );
          });
        },
        child: Container(
          color: Colors.transparent, 
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            children: [
              Positioned(
                left: _pan.dx,
                top: _pan.dy,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..scale(_zoom)
                    ..rotateX(_is3D ? 0.5 : 0.0) 
                    ..rotateZ(_rotation), 
                  child: GestureDetector(
                    onTapUp: (details) => _onMapTap(details.localPosition, mapElementsList),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        SizedBox(
                          width: 400,
                          height: 700, 
                          child: CustomPaint(
                            painter: Map3DPainter(
                              elements: mapElementsList, 
                              zoomLevel: _zoom,
                              mapRotation: _rotation,
                              groundColor: groundColor, 
                              is3D: _is3D, 
                              selectedShape: _selectedBuildingShape,
                              selectedLabel: _selectedBuildingLabel,
                              showLabels: _showLabels, 
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                right: 15,
                child: _buildExpandableTools(_rotation),
              ),

              AnimatedPositioned(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                bottom: _selectedBuildingLabel != null ? 0 : -500,
                left: 0,
                right: 0,
                child: Container(
                  height: 400, 
                  padding: const EdgeInsets.only(left: 20, right: 20, top: 15, bottom: 20),
                  decoration: BoxDecoration(
                    color: _isDarkMode ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, -5))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _selectedBuildingLabel ?? "Unknown Area",
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: _isDarkMode ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                          // HIDE THE SAVE BUTTON IF IT IS THE AI SHORTCUT
                          if (_selectedBuildingLabel != 'UCU NAV AI')
                            IconButton(
                              icon: Icon(
                                _selectedBuildingLabel != null && _savedBuildings.contains(_selectedBuildingLabel!) 
                                    ? Icons.bookmark 
                                    : Icons.bookmark_add_outlined,
                                color: _selectedBuildingLabel != null && _savedBuildings.contains(_selectedBuildingLabel!) 
                                    ? const Color(0xFFFFCC00) 
                                    : Colors.grey,
                                size: 26,
                              ),
                              tooltip: "Save Building",
                              onPressed: () {
                                if (_selectedBuildingLabel != null) {
                                  _toggleSaveBuilding(_selectedBuildingLabel!);
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                    content: Text(_savedBuildings.contains(_selectedBuildingLabel!) 
                                      ? "Saved to your account!" 
                                      : "Removed from saved locations"),
                                    duration: const Duration(seconds: 1),
                                  ));
                                }
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.grey),
                            onPressed: () => setState(() {
                              _selectedBuildingShape = null;
                              _selectedBuildingLabel = null;
                              FocusScope.of(context).unfocus();
                            }),
                          )
                        ],
                      ),
                      const Divider(),
                      
                      Expanded(
                        child: ListView.builder(
                          itemCount: _aiChatHistory.length,
                          itemBuilder: (context, index) {
                            final msg = _aiChatHistory[index];
                            final isAI = msg['sender'] == 'ai';
                            
                            return Align(
                              alignment: isAI ? Alignment.centerLeft : Alignment.centerRight,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isAI 
                                      ? (_isDarkMode ? Colors.grey[800] : Colors.grey[200]) 
                                      : const Color(0xFF3B5A9A),
                                  borderRadius: BorderRadius.circular(16).copyWith(
                                    bottomLeft: isAI ? const Radius.circular(0) : const Radius.circular(16),
                                    bottomRight: !isAI ? const Radius.circular(0) : const Radius.circular(16),
                                  ),
                                ),
                                child: Text(
                                  msg['text']!,
                                  style: TextStyle(
                                    color: isAI 
                                      ? (_isDarkMode ? Colors.white : Colors.black87) 
                                      : Colors.white, 
                                    fontSize: 13,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      
                      const SizedBox(height: 10),
                      
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _aiController,
                              style: TextStyle(color: _isDarkMode ? Colors.white : Colors.black87, fontSize: 14),
                              decoration: InputDecoration(
                                hintText: "Ask UCU NAV AI...",
                                hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                                filled: true,
                                fillColor: _isDarkMode ? const Color(0xFF0F172A) : Colors.grey[100],
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(25), 
                                  borderSide: BorderSide.none
                                ),
                              ),
                              onSubmitted: (val) => _sendAIMessage(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          CircleAvatar(
                            backgroundColor: const Color(0xFFFFCC00),
                            radius: 22,
                            child: IconButton(
                              icon: const Icon(Icons.send, color: Color(0xFF003366), size: 18),
                              onPressed: _sendAIMessage,
                            ),
                          )
                        ],
                      )
                    ],
                  ),
                ),
              )

            ],
          ),
        ),
      ),
      
      floatingActionButton: AnimatedPadding(
        padding: EdgeInsets.only(bottom: _selectedBuildingLabel != null ? 400.0 : 0.0),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        child: FloatingActionButton(
          backgroundColor: const Color(0xFFFFCC00),
          foregroundColor: const Color(0xFF003366),
          onPressed: _centerOnAdminBuilding, 
          tooltip: 'Center on Administrator Bldg',
          child: const Icon(Icons.my_location, size: 28),
        ),
      ),
    );
  }
}

class UCUCompassPainter extends CustomPainter {
  final bool isDarkMode;
  final bool showShadow;

  UCUCompassPainter({required this.isDarkMode, required this.showShadow});

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    final double r = size.width / 2.8; 

    final Color textColor = isDarkMode ? Colors.white : const Color(0xFF22365C);
    final Color darkShade = isDarkMode ? Colors.white70 : const Color(0xFF22365C);
    final Color lightShade = isDarkMode ? Colors.white30 : const Color(0xFF8B9BB4);
    final Color northColorDark = const Color(0xFF8B0000); 
    final Color northColorLight = const Color(0xFFD32F2F); 
    
    final Paint shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);

    void drawBulkyStarPoint(double angle, Color leftColor, Color rightColor) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);
      
      final pathLeft = Path()
        ..moveTo(0, -r)
        ..lineTo(0, 0)
        ..lineTo(-r / 3, 0)
        ..close();

      final pathRight = Path()
        ..moveTo(0, -r)
        ..lineTo(r / 3, 0)
        ..lineTo(0, 0)
        ..close();
        
      if (showShadow) {
        final combinedPath = Path()
          ..addPath(pathLeft, Offset.zero)
          ..addPath(pathRight, Offset.zero);

        canvas.save();
        canvas.translate(2.0, 2.0); 
        canvas.drawPath(combinedPath, shadowPaint);
        canvas.restore();
      }

      canvas.drawPath(pathLeft, Paint()..color = leftColor..style = PaintingStyle.fill);
      canvas.drawPath(pathRight, Paint()..color = rightColor..style = PaintingStyle.fill);
      
      canvas.restore();
    }

    drawBulkyStarPoint(0, darkShade, lightShade);                 
    drawBulkyStarPoint(math.pi / 2, northColorDark, northColorLight); 
    drawBulkyStarPoint(math.pi, darkShade, lightShade);           
    drawBulkyStarPoint(3 * math.pi / 2, darkShade, lightShade);   

    void drawText(String text, Offset offset, {bool isNorth = false}) {
      final textPainter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: isNorth ? const Color(0xFFD32F2F) : textColor, 
            fontSize: 16, 
            fontWeight: FontWeight.w900, 
            fontFamily: 'sans-serif',
            shadows: showShadow ? const [
              Shadow(
                offset: Offset(1.0, 1.0),
                blurRadius: 2.0,
                color: Colors.black54,
              ),
            ] : [],
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(canvas, offset - Offset(textPainter.width / 2, textPainter.height / 2));
    }

    drawText('W', Offset(cx, cy - r - 10));       
    drawText('N', Offset(cx + r + 10, cy), isNorth: true);       
    drawText('E', Offset(cx, cy + r + 10));       
    drawText('S', Offset(cx - r - 10, cy));       
  }

  @override
  bool shouldRepaint(covariant UCUCompassPainter oldDelegate) {
    return oldDelegate.isDarkMode != isDarkMode || oldDelegate.showShadow != showShadow;
  }
}

class Map3DPainter extends CustomPainter {
  final List<MapPolygon> elements;
  final double zoomLevel;
  final double mapRotation;
  final Color groundColor;
  final bool is3D;
  final Path? selectedShape;
  final String? selectedLabel;
  final bool showLabels; 

  Map3DPainter({
    required this.elements, 
    required this.zoomLevel, 
    required this.mapRotation, 
    required this.groundColor,
    required this.is3D,
    this.selectedShape,
    this.selectedLabel,
    required this.showLabels, 
  });

  @override
  void paint(Canvas canvas, Size size) {
    try {
      final Paint groundPaint = Paint()..color = groundColor;
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), groundPaint);

      double heightMultiplier = 1.0; 

      List<MapPolygon> groundLayer = [];
      List<MapPolygon> elevatedLayer = [];

      for (var el in elements) {
        if (el.height == 0 && el.wallColor == null && el.baseColor != Colors.transparent) {
          groundLayer.add(el);
        } else {
          elevatedLayer.add(el);
        }
      }

      for (var element in groundLayer) {
        bool isSelected = selectedShape != null && element.shape == selectedShape && element.shape.getBounds().width > 0;
        Color elBaseColor = isSelected ? const Color(0xFFFFD54F) : element.baseColor;
        
        final Paint flatPaint = Paint()
          ..color = elBaseColor
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;
        canvas.drawPath(element.shape, flatPaint);

        if (element.borderColor != null) {
          Color elBorderColor = isSelected ? Colors.white : element.borderColor!;
          final Paint flatBorderPaint = Paint()
            ..color = elBorderColor
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..strokeWidth = element.borderWidth
            ..isAntiAlias = true;
          canvas.drawPath(element.shape, flatBorderPaint);
        }
      }

      double cx = size.width / 2;
      double cy = size.height / 2;

      elevatedLayer.sort((MapPolygon a, MapPolygon b) {
        Rect boundsA = a.shape.getBounds();
        Rect boundsB = b.shape.getBounds();

        double aRotatedY = (boundsA.center.dx - cx) * math.sin(mapRotation) + (boundsA.bottom - cy) * math.cos(mapRotation) + a.zBias;
        double bRotatedY = (boundsB.center.dx - cx) * math.sin(mapRotation) + (boundsB.bottom - cy) * math.cos(mapRotation) + b.zBias;

        return aRotatedY.compareTo(bRotatedY);
      });

      double extrudeX = -math.sin(mapRotation);
      double extrudeY = -math.cos(mapRotation);

      for (var element in elevatedLayer) { 
        bool isHollowLine = element.baseColor == Colors.transparent;

        if (isHollowLine && element.wallColor == null && element.borderColor == null) {
          continue; 
        }

        bool isSelected = selectedShape != null && element.shape == selectedShape && element.shape.getBounds().width > 0;
        Color elBaseColor = isSelected ? const Color(0xFFFFD54F) : element.baseColor;
        Color elWallColor = element.wallColor != null 
            ? (isSelected ? const Color(0xFFF57F17) : element.wallColor!) 
            : Colors.transparent;

        if (is3D && element.wallColor != null && element.height > 0) {
          final Paint wallPaint = Paint()
            ..color = elWallColor
            ..style = isHollowLine ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = isHollowLine ? element.borderWidth : 0.0
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..isAntiAlias = true; 

          final Paint wallStrokePaint = Paint()
            ..color = elWallColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = isHollowLine ? element.borderWidth : (1.2 / zoomLevel)
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..isAntiAlias = true;
          
          double finalHeight = element.height * heightMultiplier;
          double stepSize = (1.0 / zoomLevel).clamp(0.1, 1.0);

          for (double i = 0; i <= finalHeight; i += stepSize) {
            canvas.save();
            canvas.translate(extrudeX * i, extrudeY * i); 
            canvas.drawPath(element.shape, wallPaint);
            if (!isHollowLine) canvas.drawPath(element.shape, wallStrokePaint); 
            canvas.restore();
          }
          
          canvas.save();
          canvas.translate(extrudeX * finalHeight, extrudeY * finalHeight); 
          
          if (isHollowLine) {
            if (element.borderColor != null || element.wallColor != null) {
              Color elBorderColor = isSelected ? Colors.white : (element.borderColor ?? element.wallColor!);
              final Paint topFencePaint = Paint()
                ..color = elBorderColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = element.borderWidth
                ..strokeJoin = StrokeJoin.round
                ..strokeCap = StrokeCap.round
                ..isAntiAlias = true;
              canvas.drawPath(element.shape, topFencePaint);
            }
          } else {
            final Paint basePaint = Paint()
              ..color = elBaseColor
              ..style = PaintingStyle.fill
              ..isAntiAlias = true;
            canvas.drawPath(element.shape, basePaint);

            final Paint borderPaint = Paint()
              ..color = isSelected ? Colors.white.withOpacity(0.6) : Colors.white.withOpacity(0.3)
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round 
              ..strokeCap = StrokeCap.round
              ..strokeWidth = isSelected ? 1.5 : 1.0
              ..isAntiAlias = true;
            canvas.drawPath(element.shape, borderPaint);
          }
          canvas.restore();
        } 
        
        else {
          if (isHollowLine) {
            if (element.borderColor != null || element.wallColor != null) {
              Color elBorderColor = isSelected ? Colors.white : (element.borderColor ?? element.wallColor!);
              final Paint flatLine = Paint()
                ..color = elBorderColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = element.borderWidth
                ..strokeJoin = StrokeJoin.round
                ..strokeCap = StrokeCap.round
                ..isAntiAlias = true;
              canvas.drawPath(element.shape, flatLine);
            }
          } else {
            if (element.baseColor != Colors.transparent) {
              final Paint flatPaint = Paint()
                ..color = elBaseColor
                ..style = PaintingStyle.fill
                ..isAntiAlias = true;
              canvas.drawPath(element.shape, flatPaint);
            }

            if (element.borderColor != null || element.wallColor != null) {
              Color elBorderColor = isSelected ? Colors.white : (element.borderColor ?? Colors.white.withOpacity(0.3));
              final Paint flatBorderPaint = Paint()
                ..color = elBorderColor
                ..style = PaintingStyle.stroke
                ..strokeJoin = StrokeJoin.round
                ..strokeCap = StrokeCap.round
                ..strokeWidth = element.borderWidth
                ..isAntiAlias = true;
              canvas.drawPath(element.shape, flatBorderPaint);
            }
          }
        }
      }

      // --- TEXT LABELS RENDER AT THE VERY END ---
      if (showLabels) { 
        for (var element in elements) {
          if (element.label != null && element.label!.isNotEmpty && zoomLevel >= element.minZoom) {
            
            bool isLabelSelected = selectedLabel != null && element.label == selectedLabel;
            Color innerTextColor = isLabelSelected ? const Color(0xFFD32F2F) : const Color(0xFF1E293B);

            final strokePainter = TextPainter(
              text: TextSpan(
                text: element.label,
                style: TextStyle(
                  fontSize: element.flatLabel ? 3.5 : 4.5, 
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.2
                    ..color = Colors.white.withOpacity(0.9),
                ),
              ),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
            );

            final fillPainter = TextPainter(
              text: TextSpan(
                text: element.label,
                style: TextStyle(
                  fontSize: element.flatLabel ? 3.5 : 4.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: innerTextColor, 
                ),
              ),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
            );

            strokePainter.layout();
            fillPainter.layout();

            canvas.save();
            
            double xOffset = 0;
            double yOffset = 0;
            if (is3D && element.height > 0) {
              xOffset = extrudeX * element.height * heightMultiplier;
              yOffset = extrudeY * element.height * heightMultiplier;
            }
            if (is3D && element.height == 0 && element.baseColor == Colors.transparent) {
              xOffset += extrudeX * 2.0;
              yOffset += extrudeY * 2.0;
            }
            
            canvas.translate(element.center.dx + xOffset, element.center.dy + yOffset);
            
            if (!element.flatLabel) {
              canvas.rotate(-mapRotation); 
            }
            
            final textOffset = Offset(-fillPainter.width / 2, -fillPainter.height / 2);
            strokePainter.paint(canvas, textOffset); 
            fillPainter.paint(canvas, textOffset);   
            
            canvas.restore();
          }
        }
      }

    } catch (e) {
      print("Canvas Paint Error: $e");
    }
  }

  @override
  bool shouldRepaint(covariant Map3DPainter oldDelegate) {
    return oldDelegate.zoomLevel != zoomLevel || 
           oldDelegate.mapRotation != mapRotation || 
           oldDelegate.groundColor != groundColor || 
           oldDelegate.is3D != is3D ||
           oldDelegate.selectedShape != selectedShape ||
           oldDelegate.selectedLabel != selectedLabel ||
           oldDelegate.showLabels != showLabels; 
  }
}

// ============================================================================
// DEDICATED SCREENS FOR SIDE DRAWER 
// ============================================================================

class BuildingDirectoryScreen extends StatefulWidget {
  final bool isDarkMode;
  final List<String> buildings;
  final Function(String) onSelect;

  const BuildingDirectoryScreen({
    super.key, 
    required this.isDarkMode, 
    required this.buildings, 
    required this.onSelect
  });

  @override
  State<BuildingDirectoryScreen> createState() => _BuildingDirectoryScreenState();
}

class _BuildingDirectoryScreenState extends State<BuildingDirectoryScreen> {
  String _searchQuery = "";

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.isDarkMode ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final textColor = widget.isDarkMode ? Colors.white70 : Colors.black87;

    final filteredBuildings = widget.buildings
        .where((b) => b.toLowerCase().contains(_searchQuery.toLowerCase()))
        .toList();

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: const Text("Buildings Directory", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF3B5A9A),
        iconTheme: const IconThemeData(color: Colors.white), 
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: TextField(
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: "Search for a building...",
                hintStyle: const TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.search, color: Colors.white),
                filled: true,
                fillColor: Colors.black26, 
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
              onChanged: (val) {
                setState(() {
                  _searchQuery = val;
                });
              },
            ),
          ),
        ),
      ),
      body: filteredBuildings.isEmpty
        ? Center(child: Text("No buildings found.", style: TextStyle(color: textColor, fontSize: 16)))
        : ListView.builder(
            itemCount: filteredBuildings.length,
            itemBuilder: (context, index) {
              final building = filteredBuildings[index];
              return ListTile(
                leading: const Icon(Icons.business, color: Color(0xFF3B5A9A)),
                title: Text(building, style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                onTap: () {
                  Navigator.pop(context); 
                  widget.onSelect(building);     
                },
              );
            },
          ),
    );
  }
}

class SavedLocationsScreen extends StatefulWidget {
  final bool isDarkMode;
  final List<String> savedBuildings;
  final Function(String) onRemove;
  final Function(String) onNavigate;

  const SavedLocationsScreen({
    super.key, 
    required this.isDarkMode, 
    required this.savedBuildings, 
    required this.onRemove,
    required this.onNavigate,
  });

  @override
  State<SavedLocationsScreen> createState() => _SavedLocationsScreenState();
}

class _SavedLocationsScreenState extends State<SavedLocationsScreen> {
  String _searchQuery = "";

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.isDarkMode ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final textColor = widget.isDarkMode ? Colors.white70 : Colors.black87;

    final filteredBuildings = widget.savedBuildings
        .where((b) => b.toLowerCase().contains(_searchQuery.toLowerCase()))
        .toList();

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: const Text("Saved Locations", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF3B5A9A),
        iconTheme: const IconThemeData(color: Colors.white), 
        bottom: widget.savedBuildings.isNotEmpty 
          ? PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: TextField(
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Search saved locations...",
                    hintStyle: const TextStyle(color: Colors.white70),
                    prefixIcon: const Icon(Icons.search, color: Colors.white),
                    filled: true,
                    fillColor: Colors.black26, 
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val;
                    });
                  },
                ),
              ),
            ) 
          : null, 
      ),
      body: widget.savedBuildings.isEmpty 
        ? Center(child: Text("No saved locations yet.", style: TextStyle(fontSize: 16, color: textColor)))
        : ListView.builder(
            itemCount: filteredBuildings.length,
            itemBuilder: (context, index) {
              final building = filteredBuildings[index];
              return ListTile(
                leading: const Icon(Icons.location_on, color: Color(0xFFD32F2F)),
                title: Text(building, style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
                subtitle: const Text("Tap to view on map", style: TextStyle(color: Colors.grey, fontSize: 12)),
                trailing: IconButton(
                  icon: const Icon(Icons.remove_circle, color: Colors.red),
                  onPressed: () {
                    widget.onRemove(building);
                    setState(() {}); 
                  },
                ),
                onTap: () {
                  Navigator.pop(context);
                  widget.onNavigate(building);
                },
              );
            },
          ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  final bool isDarkMode;
  final bool is3D;
  final Function(bool) onDarkModeChanged;
  final Function(bool) on3DModeChanged;

  const SettingsScreen({
    super.key, 
    required this.isDarkMode, 
    required this.is3D, 
    required this.onDarkModeChanged, 
    required this.on3DModeChanged
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isDarkMode ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final textColor = isDarkMode ? Colors.white70 : Colors.black87;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: const Text("Settings & Tools", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF3B5A9A),
        iconTheme: const IconThemeData(color: Colors.white), 
      ),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 16, top: 20, bottom: 10),
            child: Text("MAP PREFERENCES", style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.map, color: Color(0xFF3B5A9A)),
            title: Text("3D Map View", style: TextStyle(color: textColor)),
            value: is3D,
            activeColor: const Color(0xFFFFCC00),
            onChanged: (val) {
              on3DModeChanged(val);
              Navigator.pop(context); 
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode, color: Color(0xFF3B5A9A)),
            title: Text("Dark Mode", style: TextStyle(color: textColor)),
            value: isDarkMode,
            activeColor: const Color(0xFFFFCC00),
            onChanged: (val) {
              onDarkModeChanged(val);
              Navigator.pop(context); 
            },
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services, color: Color(0xFF3B5A9A)),
            title: Text("Clear Memory Cache", style: TextStyle(color: textColor)),
            onTap: () {
              PaintingBinding.instance.imageCache.clear();
              PaintingBinding.instance.imageCache.clearLiveImages();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Cache Cleared!")));
              Navigator.pop(context);
            },
          ),
          
          const Divider(height: 30),
          
          const Padding(
            padding: EdgeInsets.only(left: 16, top: 10, bottom: 10),
            child: Text("DEVELOPER TOOLS", style: TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          ),
          ListTile(
            leading: const Icon(Icons.edit_note, color: Colors.redAccent),
            title: Text("Visual Map Cleaner", style: TextStyle(color: textColor)),
            trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
            onTap: () {
              Navigator.pop(context); 
              Navigator.push(context, MaterialPageRoute(builder: (context) => MapEditHelperScreen())); 
            },
          ),
          ListTile(
            leading: const Icon(Icons.architecture, color: Colors.redAccent),
            title: Text("Map Tracer Pro", style: TextStyle(color: textColor)),
            trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
            onTap: () {
              Navigator.pop(context); 
              Navigator.push(context, MaterialPageRoute(builder: (context) => MapHelperScreen())); 
            },
          ),
          ListTile(
            leading: const Icon(Icons.pin_drop, color: Colors.redAccent),
            title: Text("Map Label Plotter", style: TextStyle(color: textColor)),
            trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
            onTap: () {
              Navigator.pop(context); 
              Navigator.push(context, MaterialPageRoute(builder: (context) => MapLabelHelperScreen())); 
            },
          ),
        ],
      ),
    );
  }
}