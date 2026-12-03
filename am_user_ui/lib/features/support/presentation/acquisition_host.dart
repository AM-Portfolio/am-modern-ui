import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/acquisition_api_service.dart';
import 'support_glass.dart';

/// Required post-login acquisition channel picker (no Skip).
class AcquisitionHost {
  AcquisitionHost._();

  static Future<void> _queue = Future<void>.value();
  static final Set<String> _pendingUsers = <String>{};

  static const _presets = <_AcquisitionPreset>[
    _AcquisitionPreset('google', 'Google', 'Search / Ads', _BrandMark.google),
    _AcquisitionPreset(
      'youtube',
      'YouTube',
      'Video / Content',
      _BrandMark.youtube,
    ),
    _AcquisitionPreset(
      'instagram',
      'Instagram',
      'Reel / Post / Ad',
      _BrandMark.instagram,
    ),
    _AcquisitionPreset(
      'facebook',
      'Facebook',
      'Post / Ad / Group',
      _BrandMark.facebook,
    ),
    _AcquisitionPreset('x', 'X', 'Post / Thread', _BrandMark.x),
    _AcquisitionPreset(
      'linkedin',
      'LinkedIn',
      'Post / Network',
      _BrandMark.linkedin,
    ),
    _AcquisitionPreset(
      'college',
      'College',
      'College / Event',
      _BrandMark.college,
    ),
    _AcquisitionPreset(
      'referral',
      'Referral',
      'From a friend',
      _BrandMark.referral,
    ),
    _AcquisitionPreset(
      'friends_family',
      'Friends & Family',
      'Known person',
      _BrandMark.friends,
    ),
    _AcquisitionPreset(
      'online_community',
      'Online Community',
      'Reddit / Telegram / Discord',
      _BrandMark.community,
    ),
    _AcquisitionPreset(
      'blog_news',
      'Blog / News',
      'Article / Review',
      _BrandMark.blog,
    ),
    _AcquisitionPreset('other', 'Other', 'Something else', _BrandMark.other),
  ];

  /// Checks run one at a time, so a pending check for one user never drops
  /// another user's required prompt. The same user is not queued twice.
  static Future<void> maybeShow(BuildContext context, String userId) {
    if (userId.isEmpty || !context.mounted || !_pendingUsers.add(userId)) {
      return Future<void>.value();
    }
    final run = _queue.then((_) async {
      if (!context.mounted) return;
      await _check(context, userId);
    }).whenComplete(() => _pendingUsers.remove(userId));
    _queue = run.catchError((_) {});
    return run;
  }

  static Future<void> _check(BuildContext context, String userId) async {
    try {
      final dio = Dio(
        BaseOptions(
          baseUrl: AcquisitionApiService.baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          extra: kIsWeb ? const {'withCredentials': true} : null,
        ),
      );
      AuthProviders.attachAuthInterceptor(dio);
      final api = AcquisitionApiService(dio);
      final me = await api.getMe();
      final existing = me['acquisition_source']?.toString().trim() ?? '';
      if (existing.isNotEmpty) return;
      if (!context.mounted) return;

      // A dialog route sits outside the shell's widget tree, so carry the
      // active module over to keep the module color.
      final module = context
          .getInheritedWidgetOfExactType<ModuleColorProvider>()
          ?.module;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final dialog = _AcquisitionDialog(api: api);
          return module == null
              ? dialog
              : ModuleColorProvider(module: module, child: dialog);
        },
      );
    } catch (_) {
      // Best-effort; do not block the shell.
    }
  }
}

enum _BrandMark {
  google,
  youtube,
  instagram,
  facebook,
  x,
  linkedin,
  college,
  referral,
  friends,
  community,
  blog,
  other,
}

class _AcquisitionPreset {
  const _AcquisitionPreset(this.value, this.title, this.subtitle, this.mark);

  final String value;
  final String title;
  final String subtitle;
  final _BrandMark mark;
}

/// Phones get a full-screen glass page with compact rows. Wider screens get a
/// glass dialog with the same rows in a grid.
const _kMobileBreakpoint = 640.0;

class _AcquisitionDialog extends StatefulWidget {
  const _AcquisitionDialog({required this.api});

  final AcquisitionApiService api;

  @override
  State<_AcquisitionDialog> createState() => _AcquisitionDialogState();
}

class _AcquisitionDialogState extends State<_AcquisitionDialog> {
  String? _source;
  final _detailController = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _detailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final source = _source;
    if (source == null) {
      setState(() => _error = 'Please choose how you found us');
      return;
    }
    final detail = _detailController.text.trim();
    if (source == 'other' && detail.isEmpty) {
      setState(() => _error = 'Please describe how you found us');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.setAcquisition(
        source: source,
        detail: source == 'other' ? detail : null,
      );
      if (mounted) _closeOwnRoute();
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = e.response?.data is Map
          ? (e.response!.data['detail'] ??
                    e.response!.data['message'] ??
                    e.message)
                ?.toString()
          : e.message;
      setState(() => _error = msg ?? 'Could not save. Try again.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Another prompt (e.g. the referral sheet) may be on top by the time the
  /// save finishes, so close this dialog's own route rather than the topmost.
  void _closeOwnRoute() {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    if (route == null || route.isCurrent) {
      navigator.pop();
    } else if (route.isActive) {
      navigator.removeRoute(route);
    }
  }

  void _select(_AcquisitionPreset preset) {
    setState(() {
      _source = preset.value;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final mobile = media.width < _kMobileBreakpoint;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(mobile),
        SizedBox(height: mobile ? 12 : 18),
        Expanded(child: mobile ? _buildList() : _buildGrid(media.width)),
        if (_source == 'other') ...[
          const SizedBox(height: 12),
          _buildOtherField(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: context.colors.statusError)),
        ],
        SizedBox(height: mobile ? 14 : 18),
        Align(
          alignment: mobile ? Alignment.center : Alignment.centerRight,
          child: SizedBox(
            width: mobile ? double.infinity : 260,
            child: _ContinueButton(saving: _saving, onPressed: _submit),
          ),
        ),
      ],
    );

    return PopScope(
      canPop: false,
      child: mobile
          ? Dialog.fullscreen(
              backgroundColor: context.colors.scaffoldBackground,
              child: Stack(
                children: [
                  const Positioned.fill(child: SupportAurora()),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: content,
                    ),
                  ),
                ],
              ),
            )
          : Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              backgroundColor: Colors.transparent,
              elevation: 0,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: media.width >= 900 ? 840 : 680,
                  maxHeight: media.height * 0.92,
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: ColoredBox(
                          color: context.colors.scaffoldBackground,
                          child: const SupportAurora(),
                        ),
                      ),
                    ),
                    GlassSurface(
                      radius: 28,
                      padding: const EdgeInsets.fromLTRB(28, 24, 28, 22),
                      child: content,
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  /// Glass card: megaphone tile, divider, title and hint.
  Widget _buildHeader(bool mobile) {
    final c = context.colors;
    final accent = supportAccent(context);
    return GlassSurface(
      radius: 22,
      accent: accent,
      accentStrength: 0.12,
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 14 : 18,
        vertical: mobile ? 12 : 16,
      ),
      child: Row(
        children: [
          GlassSurface(
            radius: 16,
            accent: accent,
            accentStrength: 0.30,
            child: SizedBox(
              width: mobile ? 56 : 64,
              height: mobile ? 56 : 64,
              child: Icon(
                Icons.campaign_rounded,
                color: c.textPrimary,
                size: mobile ? 30 : 34,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Container(
            width: 1,
            height: mobile ? 44 : 52,
            color: c.textPrimary.withValues(alpha: 0.14),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'How did you find Asrax?',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: mobile ? 17 : 21,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Help us understand how you discovered Asrax.',
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: mobile ? 12 : 13,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Phones: one compact row per channel, scrolling under the pinned header
  /// and Continue button.
  Widget _buildList() {
    final presets = AcquisitionHost._presets;
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: presets.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) => _AcquisitionRow(
        preset: presets[i],
        selected: _source == presets[i].value,
        enabled: !_saving,
        onTap: () => _select(presets[i]),
      ),
    );
  }

  Widget _buildGrid(double width) {
    final presets = AcquisitionHost._presets;
    return GridView.builder(
      itemCount: presets.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: width >= 900 ? 3 : 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 64,
      ),
      itemBuilder: (context, i) => _AcquisitionRow(
        preset: presets[i],
        selected: _source == presets[i].value,
        enabled: !_saving,
        onTap: () => _select(presets[i]),
      ),
    );
  }

  Widget _buildOtherField() {
    final c = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: GlassField(
            controller: _detailController,
            hint: 'Please specify how you found us',
            enabled: !_saving,
            maxLength: 500,
            onChanged: (_) => setState(() {
              if (_error != null) _error = null;
            }),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '${_detailController.text.characters.length}/500',
          style: TextStyle(color: c.textTertiary, fontSize: 12),
        ),
      ],
    );
  }
}

/// Full-width pill filled with the module color.
class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.saving, required this.onPressed});

  final bool saving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = supportAccent(context);
    final onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return Opacity(
      opacity: saving ? 0.7 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [accent, Color.lerp(accent, Colors.white, 0.22) ?? accent],
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.40),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: saving ? null : onPressed,
            child: SizedBox(
              height: 52,
              child: Center(
                child: saving
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: onAccent,
                        ),
                      )
                    : Text(
                        'Continue \u2192',
                        style: TextStyle(
                          color: onAccent,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One channel as a compact glass row: logo, title and hint, then a check
/// (selected, module color) or a chevron.
class _AcquisitionRow extends StatelessWidget {
  const _AcquisitionRow({
    required this.preset,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final _AcquisitionPreset preset;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = supportAccent(context);
    return GlassSurface(
      radius: 16,
      accent: selected ? accent : null,
      accentStrength: 0.22,
      borderWidth: selected ? 1.6 : 1,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      onTap: enabled ? onTap : null,
      child: SizedBox(
        height: 46,
        child: Row(
          children: [
            _BrandMarkIcon(mark: preset.mark, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    preset.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    preset.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 11.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            selected
                ? Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.5),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 16,
                      color:
                          ThemeData.estimateBrightnessForColor(accent) ==
                              Brightness.dark
                          ? Colors.white
                          : Colors.black87,
                    ),
                  )
                : Icon(Icons.chevron_right_rounded, color: c.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _BrandMarkIcon extends StatelessWidget {
  const _BrandMarkIcon({required this.mark, required this.size});

  final _BrandMark mark;
  final double size;

  @override
  Widget build(BuildContext context) {
    switch (mark) {
      case _BrandMark.google:
        return Image.network(
          'https://developers.google.com/identity/images/g-logo.png',
          width: size,
          height: size,
          errorBuilder: (_, _, _) =>
              _fallback(Icons.g_mobiledata, const Color(0xFF4285F4)),
        );
      case _BrandMark.youtube:
        return _tile(const Color(0xFFFF0000), Icons.play_arrow_rounded);
      case _BrandMark.instagram:
        return _tile(
          null,
          Icons.camera_alt_rounded,
          gradient: const LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
          ),
        );
      case _BrandMark.facebook:
        return _tile(const Color(0xFF1877F2), Icons.facebook_rounded);
      case _BrandMark.x:
        return _tile(Colors.black, Icons.close_rounded);
      case _BrandMark.linkedin:
        return _tile(const Color(0xFF0A66C2), Icons.business_center_rounded);
      case _BrandMark.college:
        return _soft(context, Icons.school_rounded);
      case _BrandMark.referral:
        return _soft(context, Icons.groups_rounded);
      case _BrandMark.friends:
        return _soft(context, Icons.diversity_3_rounded);
      case _BrandMark.community:
        return _soft(context, Icons.forum_rounded);
      case _BrandMark.blog:
        return _soft(context, Icons.article_rounded);
      case _BrandMark.other:
        return _soft(context, Icons.more_horiz_rounded);
    }
  }

  Widget _tile(
    Color? bg,
    IconData icon, {
    Color fg = Colors.white,
    Gradient? gradient,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: gradient == null ? bg : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Icon(icon, size: size * 0.62, color: fg),
    );
  }

  /// Non-brand channels take the module color, like the glass around them.
  Widget _soft(BuildContext context, IconData icon) {
    final accent = supportAccent(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.38),
            accent.withValues(alpha: 0.14),
          ],
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Icon(icon, size: size * 0.56, color: context.colors.textPrimary),
    );
  }

  Widget _fallback(IconData icon, Color color) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: size * 0.85),
    );
  }
}
