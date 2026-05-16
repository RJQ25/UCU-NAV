import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;

// ============================================================================
// 1. SHARED RESOURCES
// ============================================================================

class HelperItem {
  final List<Offset> points;
  final bool isLine;
  HelperItem(this.points, this.isLine);
}

enum ShapeCategory { building, shed, field, redPathWithHole, redPathNoHole, exit, entrance, orangeFence }

class EditableMapShape {
  final ShapeCategory category;
  List<Offset> points;
  List<Offset>? holePoints;
  bool isLocked;

  EditableMapShape({required this.category, required this.points, this.holePoints, this.isLocked = false});

  // Deep copy method for Undo/Redo state tracking
  EditableMapShape copy() {
    return EditableMapShape(
      category: category,
      points: List.from(points),
      holePoints: holePoints != null ? List.from(holePoints!) : null,
      isLocked: isLocked,
    );
  }
}

// ============================================================================
// 2. MAP HELPER SCREEN (For drawing Buildings and Fences)
// ============================================================================

class MapHelperScreen extends StatefulWidget {
  @override
  State<MapHelperScreen> createState() => _MapHelperScreenState();
}

class _MapHelperScreenState extends State<MapHelperScreen> {
  List<Offset> _currentDots = [];
  List<Offset> _dotsRedoStack = []; 

  final List<HelperItem> _savedItems = []; 
  final List<HelperItem> _itemsRedoStack = [];

  final List<String> _generatedCodes = [];
  final List<String> _codesRedoStack = [];
  
  final TextEditingController _labelController = TextEditingController();

  void _handleTap(TapDownDetails details) {
    setState(() {
      _currentDots.add(details.localPosition);
      _dotsRedoStack.clear(); 
    });
  }

  void _undo() {
    setState(() {
      if (_currentDots.isNotEmpty) {
        _dotsRedoStack.add(_currentDots.removeLast());
      } else if (_savedItems.isNotEmpty) {
        _itemsRedoStack.add(_savedItems.removeLast());
        _codesRedoStack.add(_generatedCodes.removeLast());
      }
    });
  }

  void _redo() {
    setState(() {
      if (_dotsRedoStack.isNotEmpty) {
        _currentDots.add(_dotsRedoStack.removeLast());
      } else if (_itemsRedoStack.isNotEmpty) {
        _savedItems.add(_itemsRedoStack.removeLast());
        _generatedCodes.add(_codesRedoStack.removeLast());
      }
    });
  }

  void _saveAsLine() {
    if (_currentDots.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("A line needs at least 2 dots!"), duration: Duration(seconds: 1)));
      return;
    }

    setState(() {
      _savedItems.add(HelperItem(List.from(_currentDots), true));
      String pts = _currentDots.map((p) => "Offset(${p.dx.toInt()}, ${p.dy.toInt()})").join(", ");
      _generatedCodes.add("..._createFenceSegments([$pts], fenceColor, fenceWallColor),");
      
      _currentDots.clear(); _dotsRedoStack.clear(); _itemsRedoStack.clear(); _codesRedoStack.clear();
      _labelController.clear(); FocusScope.of(context).unfocus(); 
    });
  }

  void _saveCurrentShape() {
    if (_currentDots.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("A shape needs at least 3 dots!"), duration: Duration(seconds: 1)));
      return;
    }

    setState(() {
      _savedItems.add(HelperItem(List.from(_currentDots), false));
      String pts = _currentDots.map((p) => "Offset(${p.dx.toInt()}, ${p.dy.toInt()})").join(", ");
      String l = _labelController.text.trim();
      _generatedCodes.add("MapPolygon(${l.isNotEmpty ? 'label: "$l", ' : ''}baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([$pts])),");
      
      _currentDots.clear(); _dotsRedoStack.clear(); _itemsRedoStack.clear(); _codesRedoStack.clear();
      _labelController.clear(); FocusScope.of(context).unfocus(); 
    });
  }

  @override
  void dispose() { _labelController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false, 
      appBar: AppBar(
        title: const Text("Map Tracer Pro", style: TextStyle(fontSize: 16)),
        backgroundColor: const Color(0xFF003366),
        actions: [
          IconButton(icon: const Icon(Icons.undo, color: Colors.white), tooltip: "Undo", onPressed: _undo),
          IconButton(icon: const Icon(Icons.redo, color: Colors.white), tooltip: "Redo", onPressed: _redo),
          IconButton(
            icon: const Icon(Icons.delete_forever, color: Colors.white), tooltip: "Clear ALL",
            onPressed: () => setState(() { _currentDots.clear(); _savedItems.clear(); _generatedCodes.clear(); _dotsRedoStack.clear(); _itemsRedoStack.clear(); _codesRedoStack.clear(); }),
          ),
          IconButton(
            icon: const Icon(Icons.cleaning_services, color: Colors.amberAccent),
            tooltip: "Go to Map Cleaner",
            onPressed: () {
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => MapEditHelperScreen()));
            },
          )
        ],
      ),
      body: Stack(
        children: [
          InteractiveViewer(
            maxScale: 10.0,
            child: Center(
              child: GestureDetector(
                onTapDown: _handleTap,
                child: Stack(
                  children: [
                    Image.asset('assets/images/map_1.png', fit: BoxFit.contain),
                    Positioned.fill(child: CustomPaint(painter: HelperPainter(_currentDots, _savedItems))),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 280, width: double.infinity,
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.95), border: const Border(top: BorderSide(color: Color(0xFF003366), width: 3))),
              child: Column(
                children: [
                  Container(
                    color: Colors.grey[200], padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(
                      children: [
                        TextField(controller: _labelController, decoration: InputDecoration(hintText: "Enter Building Name (Optional)", filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10), border: OutlineInputBorder(borderRadius: BorderRadius.circular(5)), isDense: true)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(child: ElevatedButton.icon(icon: const Icon(Icons.timeline, size: 16, color: Colors.white), label: const Text("LINE", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800]), onPressed: _saveAsLine)),
                            const SizedBox(width: 8),
                            Expanded(child: ElevatedButton.icon(icon: const Icon(Icons.domain, size: 16, color: Colors.white), label: const Text("SHAPE", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700]), onPressed: _saveCurrentShape)),
                            const SizedBox(width: 4),
                            IconButton(icon: const Icon(Icons.copy, color: Color(0xFF003366)), tooltip: "Copy All Code", onPressed: () { Clipboard.setData(ClipboardData(text: _generatedCodes.join('\n'))); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Code copied!"))); })
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.all(8), itemCount: _generatedCodes.length,
                      itemBuilder: (c, i) => Padding(padding: const EdgeInsets.only(bottom: 6), child: SelectableText(_generatedCodes[i], style: const TextStyle(fontFamily: 'monospace', fontSize: 10))),
                    ),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}

class HelperPainter extends CustomPainter {
  final List<Offset> currentDots;
  final List<HelperItem> savedItems;
  HelperPainter(this.currentDots, this.savedItems);
  @override void paint(Canvas canvas, Size size) {
    final boxPaint = Paint()..color = Colors.blue.withOpacity(0.5)..style = PaintingStyle.fill;
    final borderPaint = Paint()..color = Colors.red..style = PaintingStyle.stroke..strokeWidth = 1.0; 
    final linePaint = Paint()..color = Colors.orange[800]!..style = PaintingStyle.stroke..strokeWidth = 2.0;

    for (var item in savedItems) {
      final path = Path();
      path.moveTo(item.points[0].dx, item.points[0].dy);
      for (int i = 1; i < item.points.length; i++) path.lineTo(item.points[i].dx, item.points[i].dy);
      if (item.isLine) canvas.drawPath(path, linePaint);
      else { path.close(); canvas.drawPath(path, boxPaint); canvas.drawPath(path, borderPaint); }
    }

    if (currentDots.isNotEmpty) {
      final path = Path();
      path.moveTo(currentDots[0].dx, currentDots[0].dy);
      for (int i = 1; i < currentDots.length; i++) path.lineTo(currentDots[i].dx, currentDots[i].dy);
      canvas.drawPath(path, borderPaint);
      for (var dot in currentDots) canvas.drawCircle(dot, 2, Paint()..color = Colors.red);
    }
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ============================================================================
// 3. MAP LABEL HELPER SCREEN (For plotting standalone text on the ground)
// ============================================================================

class MapLabelHelperScreen extends StatefulWidget {
  @override
  State<MapLabelHelperScreen> createState() => _MapLabelHelperScreenState();
}

class _MapLabelHelperScreenState extends State<MapLabelHelperScreen> {
  Offset? _labelDot;
  Offset? _redoLabelDot;

  final List<Offset> _savedDots = [];
  final List<Offset> _redoDotsStack = [];

  final List<String> _generatedCodes = [];
  final List<String> _redoCodesStack = [];
  
  final TextEditingController _labelController = TextEditingController();

  void _handleTap(TapDownDetails details) {
    setState(() {
      _labelDot = details.localPosition;
      _redoLabelDot = null; 
    });
  }

  void _undo() {
    setState(() {
      if (_labelDot != null) {
        _redoLabelDot = _labelDot;
        _labelDot = null;
      } else if (_savedDots.isNotEmpty) {
        _redoDotsStack.add(_savedDots.removeLast());
        _redoCodesStack.add(_generatedCodes.removeLast());
      }
    });
  }

  void _redo() {
    setState(() {
      if (_redoLabelDot != null) {
        _labelDot = _redoLabelDot;
        _redoLabelDot = null;
      } else if (_redoDotsStack.isNotEmpty) {
        _savedDots.add(_redoDotsStack.removeLast());
        _generatedCodes.add(_redoCodesStack.removeLast());
      }
    });
  }

  void _saveLabel() {
    if (_labelDot == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Tap on the map first to place the label!"), duration: Duration(seconds: 1)));
      return;
    }
    if (_labelController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please type a name for the label!"), duration: Duration(seconds: 1)));
      return;
    }

    setState(() {
      _savedDots.add(_labelDot!);
      int x = _labelDot!.dx.toInt(); int y = _labelDot!.dy.toInt();
      String l = _labelController.text.trim();
      _generatedCodes.add('MapPolygon(label: "$l", baseColor: Colors.transparent, borderWidth: 0, height: 0, shape: _createPath([Offset($x, $y), Offset(${x+1}, $y), Offset($x, ${y+1})])),');
      
      _labelDot = null; _redoLabelDot = null; _redoDotsStack.clear(); _redoCodesStack.clear();
      _labelController.clear(); FocusScope.of(context).unfocus(); 
    });
  }

  @override
  void dispose() { _labelController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false, 
      appBar: AppBar(
        title: const Text("Map Label Plotter", style: TextStyle(fontSize: 16)),
        backgroundColor: const Color(0xFFD32F2F), 
        actions: [
          IconButton(icon: const Icon(Icons.undo, color: Colors.white), tooltip: "Undo", onPressed: _undo),
          IconButton(icon: const Icon(Icons.redo, color: Colors.white), tooltip: "Redo", onPressed: _redo),
          IconButton(
            icon: const Icon(Icons.delete_forever, color: Colors.white), tooltip: "Clear ALL",
            onPressed: () => setState(() { _labelDot = null; _savedDots.clear(); _generatedCodes.clear(); _redoDotsStack.clear(); _redoCodesStack.clear(); }),
          )
        ],
      ),
      body: Stack(
        children: [
          InteractiveViewer(
            maxScale: 10.0,
            child: Center(
              child: GestureDetector(
                onTapDown: _handleTap,
                child: Stack(
                  children: [
                    Image.asset('assets/images/map_1.png', fit: BoxFit.contain),
                    Positioned.fill(child: CustomPaint(painter: LabelHelperPainter(_labelDot, _savedDots))),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 250, width: double.infinity,
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.95), border: const Border(top: BorderSide(color: Color(0xFFD32F2F), width: 3))),
              child: Column(
                children: [
                  Container(
                    color: Colors.grey[200], padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(
                      children: [
                        TextField(controller: _labelController, decoration: InputDecoration(hintText: "Enter Name (e.g. QUADRANGLE)", filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10), border: OutlineInputBorder(borderRadius: BorderRadius.circular(5)), isDense: true)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(child: ElevatedButton.icon(icon: const Icon(Icons.pin_drop, size: 16, color: Colors.white), label: const Text("SAVE LABEL PIN", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD32F2F)), onPressed: _saveLabel)),
                            const SizedBox(width: 4),
                            IconButton(icon: const Icon(Icons.copy, color: Color(0xFFD32F2F)), tooltip: "Copy All Code", onPressed: () { Clipboard.setData(ClipboardData(text: _generatedCodes.join('\n'))); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Labels copied!"))); })
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.all(8), itemCount: _generatedCodes.length,
                      itemBuilder: (c, i) => Padding(padding: const EdgeInsets.only(bottom: 6), child: SelectableText(_generatedCodes[i], style: const TextStyle(fontFamily: 'monospace', fontSize: 10))),
                    ),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}

class LabelHelperPainter extends CustomPainter {
  final Offset? currentDot;
  final List<Offset> savedDots;
  LabelHelperPainter(this.currentDot, this.savedDots);
  @override void paint(Canvas canvas, Size size) {
    for (var dot in savedDots) canvas.drawCircle(dot, 3, Paint()..color = Colors.green);
    if (currentDot != null) {
      canvas.drawCircle(currentDot!, 4, Paint()..color = Colors.blueAccent);
      final pL = Paint()..color = Colors.blueAccent..strokeWidth = 1;
      canvas.drawLine(Offset(currentDot!.dx - 10, currentDot!.dy), Offset(currentDot!.dx + 10, currentDot!.dy), pL);
      canvas.drawLine(Offset(currentDot!.dx, currentDot!.dy - 10), Offset(currentDot!.dx, currentDot!.dy + 10), pL);
    }
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ============================================================================
// 4. VISUAL MAP CLEANER SCREEN (The ultimate pre-loaded drag & delete tool)
// ============================================================================

class MapEditHelperScreen extends StatefulWidget {
  @override
  State<MapEditHelperScreen> createState() => _MapEditHelperScreenState();
}

class _MapEditHelperScreenState extends State<MapEditHelperScreen> {
  late List<EditableMapShape> _shapes;
  
  final List<List<EditableMapShape>> _undoStack = [];
  final List<List<EditableMapShape>> _redoStack = [];
  
  bool _isMapPanMode = false; 
  EditableMapShape? _selectedShape;
  int? _draggedIndex;
  Offset? _lastPanPosition;

  @override
  void initState() {
    super.initState();
    _shapes = _loadInitialMap(); 
  }

  List<Offset> _o(List<double> coords) {
    List<Offset> res = [];
    for (int i = 0; i < coords.length; i += 2) {
      res.add(Offset(coords[i], coords[i + 1]));
    }
    return res;
  }

  void _saveState() {
    _undoStack.add(_shapes.map((s) => s.copy()).toList());
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isNotEmpty) {
      _redoStack.add(_shapes.map((s) => s.copy()).toList());
      setState(() {
        _shapes = _undoStack.removeLast();
        _selectedShape = null;
      });
    }
  }

  void _redo() {
    if (_redoStack.isNotEmpty) {
      _undoStack.add(_shapes.map((s) => s.copy()).toList());
      setState(() {
        _shapes = _redoStack.removeLast();
        _selectedShape = null;
      });
    }
  }

  // Pre-loads your existing dashboard shapes
  List<EditableMapShape> _loadInitialMap() {
    return [
      // BUILDINGS
      EditableMapShape(category: ShapeCategory.building, points: _o([101, 589, 101, 594, 107, 593, 108, 589, 101, 589])),
      EditableMapShape(category: ShapeCategory.building, points: _o([92, 521, 95, 584, 109, 582, 107, 521, 93, 521])),
      EditableMapShape(category: ShapeCategory.building, points: _o([110, 573, 113, 573, 112, 580, 110, 580, 110, 573])),
      EditableMapShape(category: ShapeCategory.building, points: _o([111, 521, 112, 550, 125, 550, 124, 520, 112, 521])),
      EditableMapShape(category: ShapeCategory.building, points: _o([131, 524, 131, 530, 143, 529, 143, 524, 131, 524])),
      EditableMapShape(category: ShapeCategory.building, points: _o([109, 456, 143, 455, 145, 519, 111, 521, 109, 456])),
      EditableMapShape(category: ShapeCategory.building, points: _o([91, 459, 104, 459, 105, 474, 93, 476, 91, 460])),
      EditableMapShape(category: ShapeCategory.building, points: _o([90, 436, 99, 436, 99, 441, 97, 442, 96, 445, 90, 446, 90, 436])),
      EditableMapShape(category: ShapeCategory.building, points: _o([96, 446, 96, 455, 100, 457, 104, 454, 104, 448, 104, 444, 100, 441, 97, 443, 96, 445])),
      EditableMapShape(category: ShapeCategory.building, points: _o([95, 420, 103, 420, 104, 433, 93, 433, 92, 427, 95, 427, 95, 420])),
      EditableMapShape(category: ShapeCategory.building, points: _o([91, 402, 88, 403, 88, 416, 102, 416, 100, 332, 88, 332, 91, 400])),
      EditableMapShape(category: ShapeCategory.building, points: _o([86, 318, 101, 317, 102, 328, 87, 329, 86, 317])),
      EditableMapShape(category: ShapeCategory.building, points: _o([87, 302, 87, 312, 102, 313, 102, 302, 87, 302])),
      EditableMapShape(category: ShapeCategory.building, points: _o([85, 275, 96, 274, 97, 286, 85, 286, 85, 274])),
      EditableMapShape(category: ShapeCategory.building, points: _o([86, 288, 96, 288, 97, 299, 86, 300, 86, 288])),
      EditableMapShape(category: ShapeCategory.building, points: _o([103, 267, 84, 268, 84, 235, 100, 234, 102, 266])),
      EditableMapShape(category: ShapeCategory.building, points: _o([118, 198, 102, 198, 105, 266, 120, 265, 118, 198])),
      EditableMapShape(category: ShapeCategory.building, points: _o([102, 181, 102, 162, 105, 158, 121, 157, 119, 142, 84, 142, 85, 181, 102, 181])),
      EditableMapShape(category: ShapeCategory.building, points: _o([146, 225, 137, 225, 137, 235, 145, 235, 146, 226])),
      EditableMapShape(category: ShapeCategory.building, points: _o([143, 238, 148, 237, 149, 243, 142, 244, 142, 241, 144, 238])),
      EditableMapShape(category: ShapeCategory.building, points: _o([134, 261, 144, 260, 145, 264, 134, 266, 134, 261])),
      EditableMapShape(category: ShapeCategory.building, points: _o([133, 320, 142, 320, 144, 345, 138, 345, 135, 342, 133, 320])),
      EditableMapShape(category: ShapeCategory.building, points: _o([139, 362, 144, 362, 145, 376, 140, 376, 139, 362])),
      EditableMapShape(category: ShapeCategory.building, points: _o([168, 322, 167, 330, 146, 332, 140, 267, 153, 267, 160, 322, 168, 322])),
      EditableMapShape(category: ShapeCategory.building, points: _o([147, 264, 149, 252, 272, 264, 271, 277, 148, 264])),
      EditableMapShape(category: ShapeCategory.building, points: _o([273, 258, 276, 258, 275, 276, 271, 276, 273, 258])),
      EditableMapShape(category: ShapeCategory.building, points: _o([277, 258, 295, 260, 294, 278, 275, 277, 277, 258])),
      EditableMapShape(category: ShapeCategory.building, points: _o([281, 282, 294, 283, 290, 328, 277, 327, 281, 282])),
      EditableMapShape(category: ShapeCategory.building, points: _o([301, 255, 310, 256, 308, 278, 299, 278, 301, 254])),
      EditableMapShape(category: ShapeCategory.building, points: _o([310, 262, 308, 278, 311, 279, 312, 263, 311, 263])),
      EditableMapShape(category: ShapeCategory.building, points: _o([314, 264, 318, 265, 318, 271, 313, 271, 314, 264])),
      EditableMapShape(category: ShapeCategory.building, points: _o([247, 332, 276, 335, 275, 347, 247, 345, 248, 333])),
      EditableMapShape(category: ShapeCategory.building, points: _o([166, 338, 241, 341, 243, 327, 169, 325, 166, 338])),
      EditableMapShape(category: ShapeCategory.building, points: _o([226, 296, 240, 296, 238, 324, 223, 322, 226, 296])),
      
      // SHED
      EditableMapShape(category: ShapeCategory.shed, points: _o([125, 129, 129, 128, 130, 133, 125, 134, 125, 129])),

      // FIELDS
      EditableMapShape(category: ShapeCategory.field, points: _o([169, 272, 207, 275, 205, 320, 167, 318, 166, 304, 169, 303, 170, 286, 168, 285, 170, 272])),
      EditableMapShape(category: ShapeCategory.field, points: _o([172, 204, 198, 209, 192, 238, 165, 234, 171, 204])),
      EditableMapShape(category: ShapeCategory.field, points: _o([101, 231, 100, 184, 84, 183, 85, 232, 101, 231])),
      EditableMapShape(category: ShapeCategory.field, points: _o([196, 196, 201, 187, 176, 165, 170, 174, 160, 170, 162, 191, 195, 195])),
      
      // MORE BUILDINGS
      EditableMapShape(category: ShapeCategory.building, points: _o([228, 218, 238, 220, 233, 247, 223, 245, 228, 218])),
      EditableMapShape(category: ShapeCategory.building, points: _o([212, 213, 229, 217, 223, 244, 207, 241, 212, 214])),
      EditableMapShape(category: ShapeCategory.building, points: _o([203, 212, 212, 214, 208, 239, 197, 236, 202, 212])),
      EditableMapShape(category: ShapeCategory.building, points: _o([290, 238, 284, 244, 228, 197, 235, 190, 290, 237])),
      EditableMapShape(category: ShapeCategory.building, points: _o([234, 189, 227, 195, 168, 147, 171, 142, 174, 145, 179, 145, 234, 188])),
      EditableMapShape(category: ShapeCategory.building, points: _o([139, 141, 139, 150, 148, 150, 149, 154, 159, 157, 171, 141, 139, 141])),
      EditableMapShape(category: ShapeCategory.building, points: _o([140, 125, 136, 125, 137, 116, 136, 116, 135, 70, 139, 68, 139, 76, 143, 76, 141, 116, 140, 119, 140, 125])),
      EditableMapShape(category: ShapeCategory.building, points: _o([139, 45, 139, 68, 142, 69, 153, 58, 139, 45])),

      // RED PATHS
      EditableMapShape(
        category: ShapeCategory.redPathWithHole, 
        points: _o([137, 164, 129, 162, 130, 221, 133, 221, 133, 226, 129, 227, 130, 262, 121, 296, 122, 338, 130, 338, 130, 343, 122, 343, 123, 447, 119, 447, 116, 343, 107, 342, 107, 338, 115, 338, 115, 296, 124, 261, 124, 227, 121, 227, 121, 222, 124, 222, 123, 158, 121, 136, 128, 135, 127, 127, 137, 125, 140, 128, 139, 140, 139, 150, 150, 155, 151, 157, 171, 169, 169, 173, 159, 167, 160, 190, 161, 193, 174, 193, 195, 198, 204, 200, 203, 202, 178, 197, 172, 196, 163, 195, 152, 194, 162, 197, 171, 199, 202, 205, 201, 208, 182, 204, 154, 199, 153, 224, 135, 227, 136, 224, 148, 222, 148, 179, 145, 170, 136, 163]),
        holePoints: _o([152, 164, 157, 166, 157, 191, 152, 193, 150, 165, 153, 163])
      ),
      EditableMapShape(category: ShapeCategory.redPathNoHole, points: _o([273, 258, 219, 254, 186, 252, 135, 246, 132, 255, 133, 265, 129, 273, 131, 387, 139, 398, 138, 405, 138, 410, 143, 417, 144, 429, 146, 455, 149, 456, 144, 415, 141, 410, 140, 405, 142, 397, 134, 386, 132, 275, 135, 267, 135, 257, 137, 251, 210, 257, 273, 261, 273, 258])),

      // EXITS
      EditableMapShape(category: ShapeCategory.exit, points: _o([148, 389, 148, 409])),
      EditableMapShape(category: ShapeCategory.exit, points: _o([242, 344, 247, 345])),
      EditableMapShape(category: ShapeCategory.exit, points: _o([277, 329, 277, 335])),
      EditableMapShape(category: ShapeCategory.exit, points: _o([315, 263, 314, 270])),
      EditableMapShape(category: ShapeCategory.exit, points: _o([125, 69, 135, 70])),

      // ENTRANCES
      EditableMapShape(category: ShapeCategory.entrance, points: _o([123, 69, 115, 69])),
      EditableMapShape(category: ShapeCategory.entrance, points: _o([139, 45, 152, 57])),

      // ORANGE FENCES
      EditableMapShape(category: ShapeCategory.orangeFence, points: _o([142, 71, 145, 75, 143, 76, 146, 78])),
      EditableMapShape(category: ShapeCategory.orangeFence, points: _o([141, 138, 181, 139, 317, 252, 316, 262, 319, 263])),
      EditableMapShape(category: ShapeCategory.orangeFence, points: _o([317, 271, 314, 271, 312, 292, 310, 294, 306, 294, 298, 293, 291, 332, 278, 331])),
      EditableMapShape(category: ShapeCategory.orangeFence, points: _o([277, 336, 277, 347, 246, 346])),
      EditableMapShape(category: ShapeCategory.orangeFence, points: _o([241, 345, 146, 338, 148, 389])),
      EditableMapShape(category: ShapeCategory.orangeFence, points: _o([148, 409, 155, 528, 133, 530, 133, 550, 114, 552, 115, 593, 94, 600, 77, 603, 63, 139, 116, 128, 111, 15, 159, 53])),
      EditableMapShape(category: ShapeCategory.orangeFence, points: _o([123, 46, 126, 127])),
    ];
  }

  void _exportCleanedCode() {
    List<String> outputLines = [];
    
    for (var shape in _shapes) {
      String pts = shape.points.map((p) => "Offset(${p.dx.round()}, ${p.dy.round()})").join(", ");
      
      switch (shape.category) {
        case ShapeCategory.building:
          outputLines.add("MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 6, shape: _createPath([$pts])),");
          break;
        case ShapeCategory.shed:
          outputLines.add("MapPolygon(baseColor: roofColor, wallColor: wallColor, height: 3, shape: _createPath([$pts])),");
          break;
        case ShapeCategory.field:
          outputLines.add("MapPolygon(baseColor: lightYellow, wallColor: null, borderColor: logoYellow, borderWidth: 1.5, height: 0, shape: _createPath([$pts])),");
          break;
        case ShapeCategory.redPathWithHole:
          String hPts = shape.holePoints!.map((p) => "Offset(${p.dx.round()}, ${p.dy.round()})").join(", ");
          outputLines.add("MapPolygon(baseColor: lightRed, wallColor: null, borderColor: logoRed, borderWidth: 1.5, height: 0, shape: _createPathWithHole([$pts], [$hPts])),");
          break;
        case ShapeCategory.redPathNoHole:
          outputLines.add("MapPolygon(baseColor: lightRed, wallColor: null, borderColor: logoRed, borderWidth: 1.5, height: 0, shape: _createPath([$pts])),");
          break;
        case ShapeCategory.exit:
          outputLines.add("..._createFenceSegments([$pts], exitColor, exitWallColor, zBiasOffset: 3.0),");
          break;
        case ShapeCategory.entrance:
          outputLines.add("..._createFenceSegments([$pts], entranceColor, entranceWallColor, zBiasOffset: 3.0),");
          break;
        case ShapeCategory.orangeFence:
          outputLines.add("..._createFenceSegments([$pts], fenceColor, fenceWallColor),");
          break;
      }
    }

    String fullCode = "return [\n  ${outputLines.join("\n  ")}\n];";
    Clipboard.setData(ClipboardData(text: fullCode));
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("✅ Cleaned map copied! Replace your `return [...]` array in `dashboard_screen.dart`."),
        duration: Duration(seconds: 4),
        backgroundColor: Colors.teal,
      ),
    );
  }

  // --- REBUILT STRICT GEOMETRIC HIT-TESTING ---
  bool _isPointNearLine(Offset p, Offset a, Offset b, double tolerance) {
    double lineLen = (a - b).distance;
    if (lineLen == 0) return (p - a).distance < tolerance;
    double t = ((p.dx - a.dx) * (b.dx - a.dx) + (p.dy - a.dy) * (b.dy - a.dy)) / (lineLen * lineLen);
    t = math.max(0, math.min(1, t));
    Offset projection = Offset(a.dx + t * (b.dx - a.dx), a.dy + t * (b.dy - a.dy));
    return (p - projection).distance < tolerance;
  }

  void _onPanStart(DragStartDetails details) {
    double dotTouchRadius = 10.0; // Strictly small radius for dots
    _draggedIndex = null;
    _lastPanPosition = details.localPosition;
    
    // 1. Tapping a RED DOT of an already selected shape
    if (_selectedShape != null && !_selectedShape!.isLocked) {
      for (int i = 0; i < _selectedShape!.points.length; i++) {
        if ((details.localPosition - _selectedShape!.points[i]).distance < dotTouchRadius) {
          _saveState();
          setState(() => _draggedIndex = i);
          return; 
        }
      }
    }

    // 2. Select a NEW shape
    EditableMapShape? tappedShape;
    for (int i = _shapes.length - 1; i >= 0; i--) {
      final shape = _shapes[i];
      if (shape.isLocked) continue;

      if (shape.category == ShapeCategory.orangeFence || shape.category == ShapeCategory.exit || shape.category == ShapeCategory.entrance) {
        for(int j = 0; j < shape.points.length - 1; j++) {
           if(_isPointNearLine(details.localPosition, shape.points[j], shape.points[j+1], 10.0)) { // Strict tolerance
             tappedShape = shape;
             break;
           }
        }
      } else {
        Path p = Path()..moveTo(shape.points[0].dx, shape.points[0].dy);
        for(int j=1; j<shape.points.length; j++) p.lineTo(shape.points[j].dx, shape.points[j].dy);
        if (p.contains(details.localPosition)) tappedShape = shape;
      }
      if (tappedShape != null) break;
    }

    if (tappedShape != _selectedShape) {
      if (tappedShape != null) _saveState();
      setState(() => _selectedShape = tappedShape);
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_selectedShape == null || _selectedShape!.isLocked) return;
    
    if (_draggedIndex != null) {
      setState(() {
        _selectedShape!.points[_draggedIndex!] = details.localPosition;
      });
    } else if (_lastPanPosition != null) {
      final delta = details.localPosition - _lastPanPosition!;
      setState(() {
        for (int i = 0; i < _selectedShape!.points.length; i++) {
          _selectedShape!.points[i] += delta;
        }
        _lastPanPosition = details.localPosition;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[200],
      appBar: AppBar(
        title: const Text("Visual Map Cleaner", style: TextStyle(fontSize: 16)),
        backgroundColor: Colors.teal[800],
        actions: [
          IconButton(icon: const Icon(Icons.undo, color: Colors.white), tooltip: "Undo", onPressed: _undo),
          IconButton(icon: const Icon(Icons.redo, color: Colors.white), tooltip: "Redo", onPressed: _redo),
          IconButton(
            icon: const Icon(Icons.lock_open, color: Colors.greenAccent),
            tooltip: "Unlock All Shapes",
            onPressed: () {
              setState(() {
                for (var s in _shapes) s.isLocked = false;
                _selectedShape = null;
              });
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("All shapes unlocked!")));
            }
          ),
          Row(
            children: [
              Text(_isMapPanMode ? "Map Pan" : "Select & Edit", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              Switch(
                value: _isMapPanMode,
                activeColor: Colors.amber,
                onChanged: (v) => setState(() => _isMapPanMode = v),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.add_box, color: Colors.white),
            tooltip: "Go to Tracer",
            onPressed: () {
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => MapHelperScreen()));
            },
          )
        ],
      ),
      body: Stack(
        children: [
          InteractiveViewer(
            panEnabled: _isMapPanMode,
            scaleEnabled: _isMapPanMode,
            maxScale: 10.0,
            child: Center(
              child: GestureDetector(
                onPanStart: _isMapPanMode ? null : _onPanStart,
                onPanUpdate: _isMapPanMode ? null : _onPanUpdate,
                child: Stack(
                  children: [
                    Image.asset(
                      'assets/images/map_1.png', 
                      fit: BoxFit.contain,
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: VisualEditorPainter(_shapes, _selectedShape),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 100, 
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.95),
                border: Border(top: BorderSide(color: Colors.teal[800]!, width: 3)),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, -2))]
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedShape != null 
                              ? "Selected: ${_selectedShape!.category.name.toUpperCase()}" 
                              : "Tap a block or line to select it.",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _selectedShape != null ? Colors.teal[800] : Colors.grey[700]),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _selectedShape != null 
                              ? "Drag the block to move, or drag red dots to tweak shape." 
                              : "Make sure 'Select & Edit' is toggled ON at the top.",
                            style: const TextStyle(fontSize: 11, color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                    
                    if (_selectedShape != null) ...[
                      IconButton(
                        icon: const Icon(Icons.check_circle, color: Colors.green, size: 35),
                        tooltip: "LOCK SHAPE",
                        onPressed: () {
                          setState(() {
                            _selectedShape!.isLocked = true;
                            _selectedShape = null; // Deselect upon locking
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.delete, size: 16, color: Colors.white),
                        label: const Text("DELETE BLOCK", style: TextStyle(color: Colors.white, fontSize: 11)),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red[700]),
                        onPressed: () {
                          _saveState();
                          setState(() {
                            _shapes.remove(_selectedShape);
                            _selectedShape = null;
                          });
                        },
                      ),
                    ],
                    
                    const SizedBox(width: 8),
                    
                    ElevatedButton.icon(
                      icon: const Icon(Icons.copy, size: 16, color: Colors.white),
                      label: const Text("EXPORT CODE", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800]),
                      onPressed: _exportCleanedCode,
                    ),
                  ],
                ),
              ),
            ),
          )
        ],
      ),
    );
  }
}

class VisualEditorPainter extends CustomPainter {
  final List<EditableMapShape> shapes;
  final EditableMapShape? selectedShape;

  VisualEditorPainter(this.shapes, this.selectedShape);

  @override
  void paint(Canvas canvas, Size size) {
    for (var shape in shapes) {
      final path = Path();
      if(shape.points.isEmpty) continue;
      
      path.moveTo(shape.points[0].dx, shape.points[0].dy);
      for (int i = 1; i < shape.points.length; i++) path.lineTo(shape.points[i].dx, shape.points[i].dy);

      Paint paint = Paint();
      bool isLine = false;

      switch (shape.category) {
        case ShapeCategory.building:
        case ShapeCategory.shed:
          paint.color = Colors.blue.withOpacity(shape.isLocked ? 0.2 : 0.6);
          path.close();
          break;
        case ShapeCategory.field:
          paint.color = Colors.yellow.withOpacity(shape.isLocked ? 0.1 : 0.4);
          path.close();
          break;
        case ShapeCategory.redPathNoHole:
        case ShapeCategory.redPathWithHole:
          paint.color = Colors.red.withOpacity(shape.isLocked ? 0.1 : 0.4);
          path.close();
          break;
        case ShapeCategory.exit:
          paint.color = shape.isLocked ? Colors.red.withOpacity(0.3) : Colors.red[900]!;
          paint.style = PaintingStyle.stroke;
          paint.strokeWidth = 4;
          isLine = true;
          break;
        case ShapeCategory.entrance:
          paint.color = shape.isLocked ? Colors.green.withOpacity(0.3) : Colors.green[800]!;
          paint.style = PaintingStyle.stroke;
          paint.strokeWidth = 4;
          isLine = true;
          break;
        case ShapeCategory.orangeFence:
          paint.color = shape.isLocked ? Colors.orange.withOpacity(0.3) : Colors.orange[800]!;
          paint.style = PaintingStyle.stroke;
          paint.strokeWidth = 4;
          isLine = true;
          break;
      }

      if (isLine) canvas.drawPath(path, paint);
      else canvas.drawPath(path, paint..style = PaintingStyle.fill);

      if (shape == selectedShape && !shape.isLocked) {
        if (!isLine) canvas.drawPath(path, Paint()..color = Colors.cyanAccent..style = PaintingStyle.stroke..strokeWidth = 2);
        for (var dot in shape.points) {
          // NEW: Micro-dots with contrast border
          canvas.drawCircle(dot, 3.0, Paint()..color = Colors.redAccent);
          canvas.drawCircle(dot, 3.0, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.0);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
// --- END COPYING HERE ---