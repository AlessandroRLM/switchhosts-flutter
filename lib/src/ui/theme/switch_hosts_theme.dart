import 'package:material_ui/material_ui.dart';

final class SwitchHostsColors extends ThemeExtension<SwitchHostsColors> {
  const SwitchHostsColors({
    required this.primary,
    required this.border0,
    required this.border1,
    required this.fontColor,
    required this.fontWeak,
    required this.topBarBg,
    required this.topBarReadOnlyBg,
    required this.leftPanelBg,
    required this.selectedBg,
    required this.hoverBg,
    required this.mainBg,
    required this.statusBarBg,
    required this.switchOn,
    required this.switchOff,
    required this.switchTrackOff,
    required this.editorBg,
    required this.editorReadOnlyBg,
    required this.editorText,
    required this.editorComment,
    required this.editorIp,
    required this.editorError,
    required this.editorLineNumber,
    required this.editorGutterBg,
  });

  static const SwitchHostsColors light = SwitchHostsColors(
    primary: Color(0xFF007AFF),
    border0: Color(0xFFCCCCCC),
    border1: Color(0xFFD5D3D9),
    fontColor: Color(0xFF000000),
    fontWeak: Color(0xFF999999),
    topBarBg: Color(0xFFFFFFFF),
    topBarReadOnlyBg: Color(0xFFF5F5F5),
    leftPanelBg: Color(0xFFEDEBF1),
    selectedBg: Color(0xFFCBDEF6),
    hoverBg: Color(0xFFF2F1F5),
    mainBg: Color(0xFFFFFFFF),
    statusBarBg: Color(0xFFF0F1F1),
    switchOn: Color(0xFF91D982),
    switchOff: Color(0xFF999999),
    switchTrackOff: Color(0xFFCCCCCC),
    editorBg: Color(0xFFFFFFFF),
    editorReadOnlyBg: Color(0xFFF5F5F5),
    editorText: Color(0xFF000000),
    editorComment: Color(0xFF009900),
    editorIp: Color(0xFF096DD9),
    editorError: Color(0xFFCC3366),
    editorLineNumber: Color(0xFF999999),
    editorGutterBg: Color(0xFFFFFFFF),
  );

  static const SwitchHostsColors dark = SwitchHostsColors(
    primary: Color(0xFF2A6CB1),
    border0: Color(0xFF464B52),
    border1: Color(0xFF585858),
    fontColor: Color(0xFFCCCCCC),
    fontWeak: Color(0xFF888888),
    topBarBg: Color(0xFF272B34),
    topBarReadOnlyBg: Color(0xFF3C434E),
    leftPanelBg: Color(0xFF1F242A),
    selectedBg: Color(0xFF475566),
    hoverBg: Color(0xFF323C48),
    mainBg: Color(0xFF262B33),
    statusBarBg: Color(0xFF272B34),
    switchOn: Color(0xFF1BAB00),
    switchOff: Color(0xFFBFBFBF),
    switchTrackOff: Color(0xFF656565),
    editorBg: Color(0xFF272C35),
    editorReadOnlyBg: Color(0xFF2D333C),
    editorText: Color(0xFFCCCCCC),
    editorComment: Color(0xFF91AF91),
    editorIp: Color(0xFF3787DE),
    editorError: Color(0xFFFF5990),
    editorLineNumber: Color(0xFF999999),
    editorGutterBg: Color(0xFF282C34),
  );

  final Color primary;
  final Color border0;
  final Color border1;
  final Color fontColor;
  final Color fontWeak;
  final Color topBarBg;
  final Color topBarReadOnlyBg;
  final Color leftPanelBg;
  final Color selectedBg;
  final Color hoverBg;
  final Color mainBg;
  final Color statusBarBg;
  final Color switchOn;
  final Color switchOff;
  final Color switchTrackOff;
  final Color editorBg;
  final Color editorReadOnlyBg;
  final Color editorText;
  final Color editorComment;
  final Color editorIp;
  final Color editorError;
  final Color editorLineNumber;
  final Color editorGutterBg;

  static SwitchHostsColors of(BuildContext context) {
    final ext = Theme.of(context).extension<SwitchHostsColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  SwitchHostsColors copyWith({
    Color? primary,
    Color? border0,
    Color? border1,
    Color? fontColor,
    Color? fontWeak,
    Color? topBarBg,
    Color? topBarReadOnlyBg,
    Color? leftPanelBg,
    Color? selectedBg,
    Color? hoverBg,
    Color? mainBg,
    Color? statusBarBg,
    Color? switchOn,
    Color? switchOff,
    Color? switchTrackOff,
    Color? editorBg,
    Color? editorReadOnlyBg,
    Color? editorText,
    Color? editorComment,
    Color? editorIp,
    Color? editorError,
    Color? editorLineNumber,
    Color? editorGutterBg,
  }) {
    return SwitchHostsColors(
      primary: primary ?? this.primary,
      border0: border0 ?? this.border0,
      border1: border1 ?? this.border1,
      fontColor: fontColor ?? this.fontColor,
      fontWeak: fontWeak ?? this.fontWeak,
      topBarBg: topBarBg ?? this.topBarBg,
      topBarReadOnlyBg: topBarReadOnlyBg ?? this.topBarReadOnlyBg,
      leftPanelBg: leftPanelBg ?? this.leftPanelBg,
      selectedBg: selectedBg ?? this.selectedBg,
      hoverBg: hoverBg ?? this.hoverBg,
      mainBg: mainBg ?? this.mainBg,
      statusBarBg: statusBarBg ?? this.statusBarBg,
      switchOn: switchOn ?? this.switchOn,
      switchOff: switchOff ?? this.switchOff,
      switchTrackOff: switchTrackOff ?? this.switchTrackOff,
      editorBg: editorBg ?? this.editorBg,
      editorReadOnlyBg: editorReadOnlyBg ?? this.editorReadOnlyBg,
      editorText: editorText ?? this.editorText,
      editorComment: editorComment ?? this.editorComment,
      editorIp: editorIp ?? this.editorIp,
      editorError: editorError ?? this.editorError,
      editorLineNumber: editorLineNumber ?? this.editorLineNumber,
      editorGutterBg: editorGutterBg ?? this.editorGutterBg,
    );
  }

  @override
  SwitchHostsColors lerp(ThemeExtension<SwitchHostsColors>? other, double t) {
    if (other is! SwitchHostsColors) return this;
    return SwitchHostsColors(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      border0: Color.lerp(border0, other.border0, t) ?? border0,
      border1: Color.lerp(border1, other.border1, t) ?? border1,
      fontColor: Color.lerp(fontColor, other.fontColor, t) ?? fontColor,
      fontWeak: Color.lerp(fontWeak, other.fontWeak, t) ?? fontWeak,
      topBarBg: Color.lerp(topBarBg, other.topBarBg, t) ?? topBarBg,
      topBarReadOnlyBg:
          Color.lerp(topBarReadOnlyBg, other.topBarReadOnlyBg, t) ??
          topBarReadOnlyBg,
      leftPanelBg: Color.lerp(leftPanelBg, other.leftPanelBg, t) ?? leftPanelBg,
      selectedBg: Color.lerp(selectedBg, other.selectedBg, t) ?? selectedBg,
      hoverBg: Color.lerp(hoverBg, other.hoverBg, t) ?? hoverBg,
      mainBg: Color.lerp(mainBg, other.mainBg, t) ?? mainBg,
      statusBarBg: Color.lerp(statusBarBg, other.statusBarBg, t) ?? statusBarBg,
      switchOn: Color.lerp(switchOn, other.switchOn, t) ?? switchOn,
      switchOff: Color.lerp(switchOff, other.switchOff, t) ?? switchOff,
      switchTrackOff:
          Color.lerp(switchTrackOff, other.switchTrackOff, t) ?? switchTrackOff,
      editorBg: Color.lerp(editorBg, other.editorBg, t) ?? editorBg,
      editorReadOnlyBg:
          Color.lerp(editorReadOnlyBg, other.editorReadOnlyBg, t) ??
          editorReadOnlyBg,
      editorText: Color.lerp(editorText, other.editorText, t) ?? editorText,
      editorComment:
          Color.lerp(editorComment, other.editorComment, t) ?? editorComment,
      editorIp: Color.lerp(editorIp, other.editorIp, t) ?? editorIp,
      editorError: Color.lerp(editorError, other.editorError, t) ?? editorError,
      editorLineNumber:
          Color.lerp(editorLineNumber, other.editorLineNumber, t) ??
          editorLineNumber,
      editorGutterBg:
          Color.lerp(editorGutterBg, other.editorGutterBg, t) ?? editorGutterBg,
    );
  }
}

ThemeData buildSwitchHostsTheme(Brightness brightness) {
  final palette = brightness == Brightness.dark
      ? SwitchHostsColors.dark
      : SwitchHostsColors.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: palette.primary,
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.mainBg,
    dividerColor: palette.border1,
    extensions: <ThemeExtension<Object?>>[palette],
  );
}
