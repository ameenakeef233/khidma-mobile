import 'package:flutter/material.dart';

abstract final class KhidmaColors {
  static const primary = Color(0xFF3B2A22); // espresso (butang, ikon)
  static const accent = Color(0xFFA0472B); // karat (aksen)
  static const deepGreen = Color(0xFF241C18); // nama lama dikekalkan
  static const softGreen = Color(0xFFF3E7DE); // chip, latar ikon
  static const background = Color(0xFFFAF3EE); // cream
  static const ink = Color(0xFF241C18);
  static const mutedInk = Color(0xFF78695F);
  static const card = Colors.white;
}

/// Semantic colours for screens which share the original light palette.
@immutable
class KhidmaPalette extends ThemeExtension<KhidmaPalette> {
  const KhidmaPalette({this.dark = false});
  final bool dark;
  Color get primary => dark ? const Color(0xFFE9C6AD) : KhidmaColors.primary;
  Color get actionSurface =>
      dark ? const Color(0xFF49362B) : KhidmaColors.primary;
  Color get accent => dark ? const Color(0xFFF1AB89) : KhidmaColors.accent;
  Color get deepGreen => ink;
  Color get softGreen =>
      dark ? const Color(0xFF40332C) : KhidmaColors.softGreen;
  Color get background =>
      dark ? const Color(0xFF181411) : KhidmaColors.background;
  Color get ink => dark ? const Color(0xFFF5EBE3) : KhidmaColors.ink;
  Color get mutedInk => dark ? const Color(0xFFC5B4A8) : KhidmaColors.mutedInk;
  String? get mapStyle => dark
      ? '[{"elementType":"geometry","stylers":[{"color":"#24201c"}]},{"elementType":"labels.text.fill","stylers":[{"color":"#d7c6b8"}]},{"elementType":"labels.text.stroke","stylers":[{"color":"#24201c"}]},{"featureType":"road","elementType":"geometry","stylers":[{"color":"#453b32"}]},{"featureType":"water","elementType":"geometry","stylers":[{"color":"#152f37"}]}]'
      : null;
  Color get card => dark ? const Color(0xFF27211C) : KhidmaColors.card;
  @override
  KhidmaPalette copyWith({bool? dark}) =>
      KhidmaPalette(dark: dark ?? this.dark);
  @override
  KhidmaPalette lerp(covariant KhidmaPalette? other, double t) =>
      t < .5 ? this : other ?? this;
}

extension KhidmaPaletteContext on BuildContext {
  KhidmaPalette get khidma =>
      Theme.of(this).extension<KhidmaPalette>() ?? const KhidmaPalette();
}

abstract final class KhidmaLayout {
  static const pageInset = 20.0;
  static const toolbarActionsPadding = EdgeInsetsDirectional.only(
    end: pageInset,
  );
  static const smallGap = 8.0;
  static const itemGap = 16.0;
  static const sectionGap = 24.0;
  static const cardPadding = EdgeInsets.all(pageInset);
  static const sectionTitle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );
  static const pagePadding = EdgeInsets.fromLTRB(
    pageInset,
    pageInset,
    pageInset,
    32,
  );
  static const cardRadius = BorderRadius.all(Radius.circular(24));
  static const smallRadius = BorderRadius.all(Radius.circular(16));
  static const cardShadow = [
    BoxShadow(color: Color(0x143B2A22), blurRadius: 22, offset: Offset(0, 8)),
  ];
}

/// Card surface that keeps ListTile ink on top of the card decoration.
class KhidmaMenuCard extends StatelessWidget {
  const KhidmaMenuCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.cardRadius,
      boxShadow: KhidmaLayout.cardShadow,
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: KhidmaLayout.cardRadius,
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}
