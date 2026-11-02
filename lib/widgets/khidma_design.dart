import 'package:flutter/material.dart';

abstract final class KhidmaColors {
  static const primary = Color(0xFF3B2A22); // espresso (butang, ikon)
  static const accent = Color(0xFFA0472B); // karat (aksen)
  static const deepGreen = Color(0xFF241C18); // nama lama dikekalkan
  static const softGreen = Color(0xFFF3E7DE); // chip, latar ikon
  static const background = Color(0xFFFAF3EE); // cream
  static const ink = Color(0xFF241C18);
  static const mutedInk = Color(0xFF8C7B70);
  static const card = Colors.white;
}

abstract final class KhidmaLayout {
  static const pagePadding = EdgeInsets.fromLTRB(20, 20, 20, 32);
  static const cardRadius = BorderRadius.all(Radius.circular(24));
  static const smallRadius = BorderRadius.all(Radius.circular(16));
  static const cardShadow = [
    BoxShadow(color: Color(0x143B2A22), blurRadius: 22, offset: Offset(0, 8)),
  ];
}