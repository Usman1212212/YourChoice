import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

class ShowAr extends StatelessWidget {
  final String modelPath;
  final String itemName;

  const ShowAr({Key? key, required this.modelPath, required this.itemName})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(itemName),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      ),
      body: ModelViewer(
        src: modelPath,
        alt: itemName,
        ar: true,
        autoRotate: true,
        cameraControls: true,
        backgroundColor: Colors.black,
        disableZoom: false,
        cameraOrbit: "45deg 55deg 3m",
        fieldOfView: "30deg",
      ),
    );
  }
}
