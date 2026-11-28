// Imports core Flutter material design widgets and theming components.
import 'package:flutter/material.dart';
// Imports math utilities for rotor blade geometric calculations.
import 'dart:math' as math;
// Imports HardwareBridge models and state definitions.
import '../services/hardware_bridge.dart';

// VirtualArduinoBoard renders the pure 2x2 glassmorphic Smart-Home Hub grid matching the Sleek Smart-Home Hub design.
class VirtualArduinoBoard extends StatefulWidget {
  final HardwareBridge bridge;
  final VoidCallback? onInteraction;

  const VirtualArduinoBoard({
    super.key,
    required this.bridge,
    this.onInteraction,
  });

  @override
  State<VirtualArduinoBoard> createState() => _VirtualArduinoBoardState();
}

class _VirtualArduinoBoardState extends State<VirtualArduinoBoard> with TickerProviderStateMixin {
  late AnimationController _fanController;
  late AnimationController _rgbCycleController;
  late Animation<double> _rainbowHueAnimation;

  @override
  void initState() {
    super.initState();

    _fanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _rgbCycleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );

    _rainbowHueAnimation = Tween<double>(begin: 0.0, end: 360.0).animate(_rgbCycleController);

    _updateAnimationStates();
    widget.bridge.addListener(_onBridgeChanged);
  }

  void _onBridgeChanged() {
    _updateAnimationStates();
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant VirtualArduinoBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bridge != widget.bridge) {
      oldWidget.bridge.removeListener(_onBridgeChanged);
      widget.bridge.addListener(_onBridgeChanged);
      _updateAnimationStates();
    }
  }

  void _updateAnimationStates() {
    if (widget.bridge.relay2On) {
      if (!_fanController.isAnimating) {
        _fanController.repeat();
      }
    } else {
      if (_fanController.isAnimating) {
        _fanController.stop();
      }
    }

    if (widget.bridge.rgbMode == RgbMode.cycle) {
      if (!_rgbCycleController.isAnimating) {
        _rgbCycleController.repeat();
      }
    } else {
      if (_rgbCycleController.isAnimating) {
        _rgbCycleController.stop();
      }
    }
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_onBridgeChanged);
    _fanController.dispose();
    _rgbCycleController.dispose();
    super.dispose();
  }

  // Resolves the current display color for the RGB Mood Light tile.
  Color _resolveRgbColor() {
    switch (widget.bridge.rgbMode) {
      case RgbMode.off:
        return const Color(0xFF5A6270);
      case RgbMode.red:
        return const Color(0xFFEF4444);
      case RgbMode.green:
        return const Color(0xFF10B981);
      case RgbMode.blue:
        return const Color(0xFF3B82F6);
      case RgbMode.white:
        return const Color(0xFFF8FAFC);
      case RgbMode.cycle:
        return HSLColor.fromAHSL(1.0, _rainbowHueAnimation.value, 1.0, 0.62).toColor();
    }
  }

  // Opens a sleek glassmorphic bottom sheet for picking RGB Mood Light colors.
  void _showRgbPickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1F2B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.0)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20.0, 14.0, 20.0, 24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40.0,
                      height: 4.0,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(2.0),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16.0),
                  const Text(
                    'RGB Mood Light',
                    style: TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 17.0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4.0),
                  const Text(
                    'Choose a mood color or turn off (Pins D3, D5, D6)',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.0),
                  ),
                  const SizedBox(height: 16.0),
                  Wrap(
                    spacing: 10.0,
                    runSpacing: 10.0,
                    children: [
                      _buildRgbOption('Red', const Color(0xFFEF4444), RgbMode.red, setSheetState),
                      _buildRgbOption('Green', const Color(0xFF10B981), RgbMode.green, setSheetState),
                      _buildRgbOption('Blue', const Color(0xFF3B82F6), RgbMode.blue, setSheetState),
                      _buildRgbOption('White', const Color(0xFFF8FAFC), RgbMode.white, setSheetState),
                      _buildRgbOption('Party', const Color(0xFFA855F7), RgbMode.cycle, setSheetState),
                      _buildRgbOption('Off', const Color(0xFF64748B), RgbMode.off, setSheetState),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRgbOption(String label, Color color, RgbMode mode, StateSetter setSheetState) {
    final isSelected = widget.bridge.rgbMode == mode;
    return InkWell(
      onTap: () {
        widget.onInteraction?.call();
        widget.bridge.setRgb(mode);
        setSheetState(() {});
        Navigator.pop(context);
      },
      borderRadius: BorderRadius.circular(999.0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 9.0),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.20) : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(999.0),
          border: Border.all(
            color: isSelected ? color.withOpacity(0.8) : Colors.white.withOpacity(0.12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10.0,
              height: 10.0,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8.0),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? const Color(0xFFF8FAFC) : const Color(0xFFCBD5E1),
                fontSize: 13.0,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Row 1: Light & Fan
        Row(
          children: [
            Expanded(
              child: AspectRatio(
                aspectRatio: 0.96,
                child: _buildHeroTile(
                  title: 'Light',
                  isOn: widget.bridge.relay1On,
                  accentColor: const Color(0xFFFBBF24),
                  onTap: () {
                    widget.onInteraction?.call();
                    widget.bridge.toggleRelay(1);
                  },
                  iconWidget: _buildGlowingIcon(
                    isOn: widget.bridge.relay1On,
                    accentColor: const Color(0xFFFBBF24),
                    child: Icon(
                      Icons.lightbulb_rounded,
                      size: 54.0,
                      color: widget.bridge.relay1On
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFF5A6270),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16.0),
            Expanded(
              child: AspectRatio(
                aspectRatio: 0.96,
                child: _buildHeroTile(
                  title: 'Fan',
                  isOn: widget.bridge.relay2On,
                  accentColor: const Color(0xFF22D3EE),
                  onTap: () {
                    widget.onInteraction?.call();
                    widget.bridge.toggleRelay(2);
                  },
                  iconWidget: _buildGlowingIcon(
                    isOn: widget.bridge.relay2On,
                    accentColor: const Color(0xFF22D3EE),
                    child: RotationTransition(
                      turns: _fanController,
                      child: SizedBox(
                        width: 52.0,
                        height: 52.0,
                        child: CustomPaint(
                          painter: CoolingFanRotorPainter(
                            color: widget.bridge.relay2On
                                ? const Color(0xFF06B6D4)
                                : const Color(0xFF71717A),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16.0),

        // Row 2: Plug / TV & RGB Mood Light
        Row(
          children: [
            Expanded(
              child: AspectRatio(
                aspectRatio: 0.96,
                child: _buildHeroTile(
                  title: 'Plug / TV',
                  isOn: widget.bridge.relay3On,
                  accentColor: const Color(0xFF60A5FA),
                  onTap: () {
                    widget.onInteraction?.call();
                    widget.bridge.toggleRelay(3);
                  },
                  iconWidget: _buildGlowingIcon(
                    isOn: widget.bridge.relay3On,
                    accentColor: const Color(0xFF60A5FA),
                    child: Icon(
                      Icons.tv_rounded,
                      size: 52.0,
                      color: widget.bridge.relay3On
                          ? const Color(0xFF93C5FD)
                          : const Color(0xFF5A6270),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16.0),
            Expanded(
              child: AspectRatio(
                aspectRatio: 0.96,
                child: AnimatedBuilder(
                  animation: _rgbCycleController,
                  builder: (context, child) {
                    final isRgbOn = widget.bridge.rgbMode != RgbMode.off;
                    final rgbColor = isRgbOn ? _resolveRgbColor() : const Color(0xFFA855F7);

                    return _buildHeroTile(
                      title: 'RGB Mood Light',
                      isOn: isRgbOn,
                      accentColor: rgbColor,
                      onTap: _showRgbPickerSheet,
                      iconWidget: _buildGlowingIcon(
                        isOn: isRgbOn,
                        accentColor: rgbColor,
                        child: SizedBox(
                          width: 52.0,
                          height: 52.0,
                          child: CustomPaint(
                            painter: MoodLampPainter(
                              color: isRgbOn ? rgbColor : const Color(0xFF5A6270),
                              isOn: isRgbOn,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGlowingIcon({
    required bool isOn,
    required Color accentColor,
    required Widget child,
  }) {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (isOn)
          Container(
            width: 58.0,
            height: 58.0,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: accentColor.withOpacity(0.45),
                  blurRadius: 28.0,
                  spreadRadius: 4.0,
                ),
              ],
            ),
          ),
        child,
      ],
    );
  }

  // Builds a square glassmorphic smart-home tile matching the Sleek Smart-Home Hub mockup.
  Widget _buildHeroTile({
    required String title,
    required bool isOn,
    required Color accentColor,
    required VoidCallback onTap,
    required Widget iconWidget,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 16.0),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isOn
                ? [
                    const Color(0xFF2D3342).withOpacity(0.82),
                    const Color(0xFF202531).withOpacity(0.88),
                  ]
                : [
                    const Color(0xFF252A36).withOpacity(0.65),
                    const Color(0xFF1A1E28).withOpacity(0.76),
                  ],
          ),
          borderRadius: BorderRadius.circular(24.0),
          border: Border.all(
            color: isOn
                ? accentColor.withOpacity(0.60)
                : Colors.white.withOpacity(0.14),
            width: 1.2,
          ),
          boxShadow: isOn
              ? [
                  BoxShadow(
                    color: accentColor.withOpacity(0.20),
                    blurRadius: 24.0,
                    spreadRadius: 1.0,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.22),
                    blurRadius: 16.0,
                    offset: const Offset(0.0, 6.0),
                  ),
                ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFF1F5F9),
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            Expanded(
              child: Center(child: iconWidget),
            ),
            Text(
              isOn ? 'ON' : 'OFF',
              style: TextStyle(
                color: isOn ? accentColor : const Color(0xFF8B94A3),
                fontSize: 14.0,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// CustomPainter rendering a clean table-lamp silhouette for the RGB Mood Light tile.
class MoodLampPainter extends CustomPainter {
  final Color color;
  final bool isOn;

  const MoodLampPainter({required this.color, required this.isOn});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final shadePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final shadePath = Path()
      ..moveTo(w * 0.30, h * 0.14)
      ..lineTo(w * 0.70, h * 0.14)
      ..lineTo(w * 0.80, h * 0.56)
      ..lineTo(w * 0.20, h * 0.56)
      ..close();
    canvas.drawPath(shadePath, shadePaint);

    // Subtle bright center inside shade when active.
    if (isOn) {
      final innerPaint = Paint()
        ..color = Colors.white.withOpacity(0.45)
        ..style = PaintingStyle.fill;
      final innerPath = Path()
        ..moveTo(w * 0.38, h * 0.20)
        ..lineTo(w * 0.62, h * 0.20)
        ..lineTo(w * 0.68, h * 0.52)
        ..lineTo(w * 0.32, h * 0.52)
        ..close();
      canvas.drawPath(innerPath, innerPaint);
    }

    final stemPaint = Paint()
      ..color = color
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Central stem
    canvas.drawLine(Offset(w * 0.50, h * 0.56), Offset(w * 0.50, h * 0.84), stemPaint);
    // Base
    canvas.drawLine(Offset(w * 0.32, h * 0.85), Offset(w * 0.68, h * 0.85), stemPaint);
    // Pull chain
    final chainPaint = Paint()
      ..color = color.withOpacity(0.85)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.63, h * 0.56), Offset(w * 0.63, h * 0.68), chainPaint);
  }

  @override
  bool shouldRepaint(covariant MoodLampPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.isOn != isOn;
  }
}

// CustomPainter rendering a realistic, aerodynamic 3-blade cooling fan rotor.
class CoolingFanRotorPainter extends CustomPainter {
  final Color color;

  const CoolingFanRotorPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.drawCircle(center, size.width * 0.14, paint);

    for (int i = 0; i < 3; i++) {
      final baseAngle = i * (2 * math.pi / 3) - (math.pi / 2);
      final path = Path();

      final innerRadius = size.width * 0.12;
      final outerRadius = size.width * 0.48;

      final p0 = center + Offset(innerRadius * math.cos(baseAngle - 0.35), innerRadius * math.sin(baseAngle - 0.35));
      final pTipLeading = center + Offset(outerRadius * math.cos(baseAngle + 0.15), outerRadius * math.sin(baseAngle + 0.15));
      final pTipTrailing = center + Offset(outerRadius * 0.88 * math.cos(baseAngle + 0.65), outerRadius * 0.88 * math.sin(baseAngle + 0.65));
      final p3 = center + Offset(innerRadius * math.cos(baseAngle + 0.45), innerRadius * math.sin(baseAngle + 0.45));

      path.moveTo(p0.dx, p0.dy);
      path.quadraticBezierTo(
        center.dx + (outerRadius * 0.6 * math.cos(baseAngle)),
        center.dy + (outerRadius * 0.6 * math.sin(baseAngle)),
        pTipLeading.dx,
        pTipLeading.dy,
      );
      path.quadraticBezierTo(
        center.dx + (outerRadius * math.cos(baseAngle + 0.42)),
        center.dy + (outerRadius * math.sin(baseAngle + 0.42)),
        pTipTrailing.dx,
        pTipTrailing.dy,
      );
      path.quadraticBezierTo(
        center.dx + (outerRadius * 0.5 * math.cos(baseAngle + 0.6)),
        center.dy + (outerRadius * 0.5 * math.sin(baseAngle + 0.6)),
        p3.dx,
        p3.dy,
      );
      path.close();

      canvas.drawPath(path, paint);
    }

    final axlePaint = Paint()
      ..color = const Color(0xFF1F2430)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, size.width * 0.055, axlePaint);
  }

  @override
  bool shouldRepaint(covariant CoolingFanRotorPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
