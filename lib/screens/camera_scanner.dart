import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class CameraScannerPage extends StatefulWidget {
  final CameraFacing initialFacing;

  const CameraScannerPage({
    super.key,
    this.initialFacing = CameraFacing.back,
  });

  @override
  State<CameraScannerPage> createState() => _CameraScannerPageState();
}

class _CameraScannerPageState extends State<CameraScannerPage> {
  late final MobileScannerController _controller;
  late CameraFacing _currentFacing;
  bool _hasDetected = false;

  @override
  void initState() {
    super.initState();
    _currentFacing = widget.initialFacing;
    _controller = MobileScannerController(
      facing: _currentFacing,
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _toggleCamera() async {
    await _controller.switchCamera();
    if (!mounted) return;
    setState(() {
      _currentFacing = _currentFacing == CameraFacing.front
          ? CameraFacing.back
          : CameraFacing.front;
    });
  }

  Future<void> _handleDetection(BarcodeCapture capture) async {
    if (_hasDetected) return;
    String? code;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value != null && value.isNotEmpty) {
        code = value;
        break;
      }
    }
    if (code == null) return;
    _hasDetected = true;
    await _controller.stop();
    if (!mounted) return;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          _currentFacing == CameraFacing.front
              ? 'Front Camera Scanner'
              : 'Back Camera Scanner',
        ),
        actions: [
          IconButton(
            tooltip: 'Switch camera',
            onPressed: _toggleCamera,
            icon: const Icon(Icons.cameraswitch_rounded),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _handleDetection,
          ),
          // Scan overlay frame
          Center(
            child: Container(
              width: 260,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.amber, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.all(24),
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.65),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24),
              ),
              child: const Text(
                'Point camera at barcode',
                style: TextStyle(color: Colors.white, letterSpacing: 0.8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}