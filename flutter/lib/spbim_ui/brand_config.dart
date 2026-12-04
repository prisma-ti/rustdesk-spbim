import 'package:flutter/material.dart';

/// Configuracao de marca em tempo de compilacao para a interface Hub Bento.
/// O valor padrao ('spbim') preserva 100% do visual SPBIM quando compilado sem flags.
class BrandConfig {
  BrandConfig._();

  static const String activeBrand = 'prisma';
  static const bool isPrisma = activeBrand == 'prisma';

  // Textos por marca
  static const String title = isPrisma ? 'Prisma Remoto' : 'SPBIM Remoto';
  static const String subtitle = isPrisma ? 'Prisma TI' : 'Hub Corporativo';
  static const String iconCaption = isPrisma ? '' : 'Hoptodesk';
  static const String orgName = isPrisma ? 'Prisma TI' : 'SPBIM';
  static const String defaultServerHost =
      isPrisma ? 'painel.prismati.com.br:31116' : 'hoptodesk.spbim.com.br';
  static const String accountConnectedLabel =
      isPrisma ? 'Conta Prisma TI conectada' : 'Conta SPBIM conectada';
  static const String avatarFallbackInitial = isPrisma ? 'P' : 'S';
  static const String departmentsSubtitle = isPrisma
      ? 'Estações organizadas por grupo e departamento na Prisma TI'
      : 'Estações organizadas por grupo e departamento na SPBIM';
  static const String loginOrConnectHint = isPrisma
      ? 'Entre na sua conta Prisma TI ou conecte pelo ID acima.'
      : 'Entre na sua conta SPBIM ou conecte pelo ID acima.';

  // Paleta por marca (compile-time const)
  static const Color sidebarBg =
      isPrisma ? Color(0xFF060A12) : Color(0xFF0F111A);
  static const Color sidebarCard =
      isPrisma ? Color(0xFF0C1525) : Color(0xFF171B29);
  static const Color sidebarBorder =
      isPrisma ? Color(0xFF1E293B) : Color(0xFF262B3D);
  static const Color sidebarMuted =
      isPrisma ? Color(0xFF94A3B8) : Color(0xFF8C96AD);
  static const Color userCardBg =
      isPrisma ? Color(0xFF0C1525) : Color(0x0AFFFFFF);
  static const Color iconTileBg =
      isPrisma ? Color(0xFF0C1525) : Colors.white;
  static const Color iconTileBorder =
      isPrisma ? Color(0xFF1E293B) : Colors.transparent;
  static const Color ink = isPrisma ? Color(0xFF0C1525) : Color(0xFF121624);

  static const Color gradientStart =
      isPrisma ? Color(0xFF22D3EE) : Color(0xFFFF5A2E);
  static const Color gradientMid =
      isPrisma ? Color(0xFFA855F7) : Color(0xFF7B2FF7);
  static const Color gradientEnd =
      isPrisma ? Color(0xFFEC4899) : Color(0xFF1A6BFF);

  static const Color accent =
      isPrisma ? Color(0xFFA855F7) : Color(0xFF1A6BFF);
  static const Color accent50 =
      isPrisma ? Color(0x77A855F7) : Color(0x771A6BFF);
  static const Color accent80 =
      isPrisma ? Color(0xAAA855F7) : Color(0xAA1A6BFF);
  static const Color idColor =
      isPrisma ? Color(0xFFA855F7) : Color(0xFF7B2FF7);
  static const Color button =
      isPrisma ? Color(0xFFEC4899) : Color(0xFFFF5A2E);
  static const Color buttonShadow =
      isPrisma ? Color(0x33A855F7) : Color(0x337B2FF7);

  static const LinearGradient navActiveGradient = isPrisma
      ? LinearGradient(
          colors: [Color(0x2822D3EE), Color(0x2EA855F7)],
        )
      : LinearGradient(
          colors: [Color(0x28FF5A2E), Color(0x2E7B2FF7)],
        );
  static const Color navActiveBorder =
      isPrisma ? Color(0x59A855F7) : Color(0x597B2FF7);

  static const Color chipActiveBg =
      isPrisma ? Color(0xFFF3E8FF) : Color(0xFFE8EFFF);
  static const Color rowConnectBg =
      isPrisma ? Color(0xFFF5F3FF) : Color(0xFFEFF4FF);
  static const Color rowConnectBorder =
      isPrisma ? Color(0xFFD8B4FE) : Color(0xFFC7D9FF);

  static const Color installBannerStart =
      isPrisma ? Color(0xFF22D3EE) : Color(0xFFFF5A2E);
  static const Color installBannerEnd =
      isPrisma ? Color(0xFFA855F7) : Color(0xFF7B2FF7);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gradientStart, gradientMid, gradientEnd],
  );
}
