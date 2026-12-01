import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/acquisition_api_service.dart';

/// Required post-login acquisition channel picker (no Skip).
class AcquisitionHost {
  AcquisitionHost._();

  static bool _inFlight = false;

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

  static Future<void> maybeShow(BuildContext context, String userId) async {
    if (_inFlight || userId.isEmpty || !context.mounted) return;
    _inFlight = true;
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

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => _AcquisitionDialog(api: api),
      );
    } catch (_) {
      // Best-effort; do not block the shell.
    } finally {
      _inFlight = false;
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
  const _AcquisitionPreset(
    this.value,
    this.title,
    this.subtitle,
    this.mark,
  );

  final String value;
  final String title;
  final String subtitle;
  final _BrandMark mark;
}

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
      if (mounted) Navigator.of(context).pop();
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response!.data['detail'] ??
                  e.response!.data['message'] ??
                  e.message)
              ?.toString()
          : e.message;
      setState(() => _error = msg ?? 'Could not save. Try again.');
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final media = MediaQuery.sizeOf(context);
    final dialogWidth = media.width >= 900
        ? 840.0
        : media.width >= 640
            ? 720.0
            : media.width - 24;
    final crossAxisCount = media.width >= 900
        ? 4
        : media.width >= 640
            ? 2
            : 1;
    final gold = colors.actionPrimaryBg;

    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: const Color(0xFF141218),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: dialogWidth,
            maxHeight: media.height * 0.92,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _MegaphoneBadge(),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'How did you find Asrax?',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 22,
                                  height: 1.2,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Help us understand how you discovered Asrax.',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.62),
                                  height: 1.35,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    itemCount: AcquisitionHost._presets.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: crossAxisCount == 1 ? 4.2 : 2.35,
                    ),
                    itemBuilder: (context, index) {
                      final preset = AcquisitionHost._presets[index];
                      return _AcquisitionCard(
                        preset: preset,
                        selected: _source == preset.value,
                        gold: gold,
                        enabled: !_saving,
                        onTap: () => setState(() {
                          _source = preset.value;
                          _error = null;
                        }),
                      );
                    },
                  ),
                ),
                if (_source == 'other') ...[
                  const SizedBox(height: 18),
                  Text(
                    'Please specify',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _detailController,
                          enabled: !_saving,
                          maxLength: 500,
                          style: const TextStyle(color: Colors.white),
                          cursorColor: gold,
                          decoration: InputDecoration(
                            counterText: '',
                            filled: true,
                            fillColor: const Color(0xFF1C1A22),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            suffixIcon: _detailController.text.isEmpty
                                ? null
                                : IconButton(
                                    icon: Icon(
                                      Icons.close,
                                      size: 18,
                                      color: Colors.white.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                    onPressed: _saving
                                        ? null
                                        : () => setState(() {
                                              _detailController.clear();
                                            }),
                                  ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: gold, width: 1.5),
                            ),
                          ),
                          onChanged: (_) {
                            setState(() {
                              if (_error != null) _error = null;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_detailController.text.characters.length} / 500',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: TextStyle(color: colors.statusError)),
                ],
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: colors.actionPrimaryFg,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.actionPrimaryFg,
                            ),
                          )
                        : const Text(
                            'Continue →',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MegaphoneBadge extends StatelessWidget {
  const _MegaphoneBadge();

  @override
  Widget build(BuildContext context) {
    final gold = context.colors.actionPrimaryBg;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            gold.withValues(alpha: 0.35),
            const Color(0xFF2A2438),
          ],
        ),
        border: Border.all(color: gold.withValues(alpha: 0.45)),
      ),
      child: Icon(Icons.campaign_rounded, color: gold, size: 28),
    );
  }
}

class _AcquisitionCard extends StatelessWidget {
  const _AcquisitionCard({
    required this.preset,
    required this.selected,
    required this.gold,
    required this.enabled,
    required this.onTap,
  });

  final _AcquisitionPreset preset;
  final bool selected;
  final Color gold;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? gold.withValues(alpha: 0.08) : const Color(0xFF1A1820),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? gold : Colors.white.withValues(alpha: 0.10),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Stack(
            children: [
              Row(
                children: [
                  _BrandMarkIcon(mark: preset.mark, size: 28),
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
                          style: const TextStyle(
                            color: Colors.white,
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
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 12,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (selected)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Icon(Icons.check_circle_rounded, size: 18, color: gold),
                ),
            ],
          ),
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
          errorBuilder: (_, __, ___) => _fallback(Icons.g_mobiledata, const Color(0xFF4285F4)),
        );
      case _BrandMark.youtube:
        return _tile(const Color(0xFFFF0000), Icons.play_arrow_rounded);
      case _BrandMark.instagram:
        return _tile(
          null,
          Icons.camera_alt_rounded,
          gradient: const LinearGradient(
            colors: [Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
          ),
        );
      case _BrandMark.facebook:
        return _tile(const Color(0xFF1877F2), Icons.facebook_rounded);
      case _BrandMark.x:
        return _tile(Colors.white, Icons.close_rounded, fg: Colors.black);
      case _BrandMark.linkedin:
        return _tile(const Color(0xFF0A66C2), Icons.business_center_rounded);
      case _BrandMark.college:
        return _soft(Icons.school_rounded);
      case _BrandMark.referral:
        return _soft(Icons.groups_rounded);
      case _BrandMark.friends:
        return _soft(Icons.diversity_3_rounded);
      case _BrandMark.community:
        return _soft(Icons.forum_rounded);
      case _BrandMark.blog:
        return _soft(Icons.article_rounded);
      case _BrandMark.other:
        return _soft(Icons.more_horiz_rounded);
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
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: size * 0.72, color: fg),
    );
  }

  Widget _soft(IconData icon) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: size * 0.62, color: Colors.white.withValues(alpha: 0.9)),
    );
  }

  Widget _fallback(IconData icon, Color color) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color, size: size * 0.85),
    );
  }
}
